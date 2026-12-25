extends SceneTree
## 0.50: what the player would see and be asked over some days (systems/sight.gd, asks.gd).
##   godot --headless --path game --script res://tools/sight050_days.gd -- \
##       [--world fresh|/abs/export.json] [--seed 3] [--from-day 45] [--days 10] [--answer first|no]
##       [--medicine N] [--regard N] [--home place] [--at x,y]
## A fresh world is founded on --seed and run untimed to --from-day (its first winter is day 45);
## an export is loaded as it is (the player set down at home if they have no place). Then --days
## days an hour at a time with the player kept fed and well where they stand: each morning
## (07:00) the reading the screen would show (Sight.top of Sight.cases for the player) and its
## cost; every ask that reaches the player and how it was answered (--answer first: the first
## answer that can be given, a "yes" kept at once off the map; no: every ask refused); the asks
## among villagers; and what the 09:00 hour (the day's asks) cost.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Places := preload("res://sim/systems/places.gd")
const SightText := preload("res://view/sight_text.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var which := String(args.get("world", "fresh"))
	var w: World
	if which == "fresh":
		w = World.new()
		w.found(defs, int(args.get("seed", "3")), "2026-11-21T00:00:00Z")
		w._defs = defs
		var to_day := int(args.get("from-day", "45"))
		if args.has("skip"):
			# --skip: the days before by the day step (as a skip lives them), the same player kept:
			# fast on a busy machine; the household's life is the years' model, not the hour's
			var Skip = load("res://sim/systems/skip.gd")
			var Tiers = load("res://sim/systems/tiers.gd")
			var keep_ai: Dictionary = w.pc_entity().ai.duplicate(true)
			Skip.begin(w, defs)
			Skip.run(w, defs, maxi(0, to_day - 1 - Clock.day(w.time)))
			w.skipping = false
			w.pc_entity().ai = keep_ai
			Tiers.promote(w, defs, w.pc_entity())
		while Clock.day(w.time) < to_day:
			Sim.run(w, defs, Clock.HOUR)
			_keep_well(w)
	else:
		var r: Dictionary = Store.read_world_file(which, defs)
		w = r.world
		w._defs = defs
		w.pc_entity().action = null
	var pc = w.pc_entity()
	# --medicine N: the player as a healer of that level; --regard N: everyone alive thinks this
	# well of the player (a respected one); --at x,y: set down there; --home place: lives there
	if args.has("medicine"):
		pc.skills["medicine"] = float(args.medicine)
	if args.has("home") and w.place_ids.has(String(args.home)):
		load("res://sim/systems/moving.gd").move(w, defs, pc, String(args.home), "test")
	if args.has("at"):
		var xy := String(args.at).split(",")
		pc.pos = Vector2i(int(xy[0]), int(xy[1]))
	if args.has("regard"):
		for o in w.living_people():
			if o != pc and o.kind == "person":
				w.opinions[Vector2i(o.id, pc.id)] = maxf(float(args.regard), float(w.opinions.get(Vector2i(o.id, pc.id), 0.0)))
	var alive := 0
	for e in w.living_people():
		if e.kind == "person" and e.alive:
			alive += 1
	print("world %s: day %d, %d alive, %s of %s, medicine %.1f" % [which.get_file(), Clock.day(w.time), alive, pc.name, Places.home_id(w, pc), Sight.medicine(defs, pc)])
	# run to the next 07:00
	while Clock.hour(w.time) != 7:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w)
	var days := int(args.get("days", "10"))
	var answer := String(args.get("answer", "first"))
	var seen := w.events.size()
	var asked_pc := 0
	var asked_npc := 0
	var npc_yes := 0
	var read_ms := []
	var ask_ms := []
	for d in days:
		for h in 24:
			if Clock.hour(w.time) == 7:
				var t0 := Time.get_ticks_usec()
				var cs: Array = Sight.cases(w, defs, pc)
				var groups: Array = Sight.top(cs)
				read_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
				print("day %d %s, 07:00 · %d cases known · reading %.1f ms" % [Clock.day(w.time), Clock.season(w.time, defs.config.calendar), cs.size(), read_ms[-1]])
				var line := SightText.morning(w, defs, pc, groups)
				print("  toast: " + (line if line != "" else "(nothing)"))
				for g in groups:
					print("  " + SightText.group_line(w, defs, g, pc))
				if Sight.left_out(groups) > 0:
					print("  ...and %d more households" % Sight.left_out(groups))
			Asks.worst_usec = 0
			Sim.run(w, defs, Clock.HOUR)
			if Clock.hour(w.time) == Asks.ASK_HOUR + 1:
				ask_ms.append(Asks.worst_usec / 1000.0)   # (the costliest minute of the asking hour)
			_keep_well(w)
			# what happened
			for i in range(seen, w.events.size()):
				var ev: Dictionary = w.events[i]
				match String(ev.kind):
					"petitioned":
						if String(ev.data.get("kind", "")) == Asks.KIND:
							asked_pc += 1
							print("  %02d:00 ASKED: %s" % [Clock.hour(w.time), Petitions.words(w, defs, pc.ai.get("petition", {}))])
					"asked_help":
						asked_npc += 1
						if int(ev.data.get("yes", 0)) == 1:
							npc_yes += 1
						print("  %02d:00 %s asked %s (%s at %s): %s" % [Clock.hour(w.time), _nm(w, ev.who[0]), _nm(w, ev.who[1]), String(ev.data.k), String(ev.data.place), "yes" if int(ev.data.yes) == 1 else "no"])
					"pledge_kept", "pledge_broken", "pledge_released", "let_down_died", "mediated", "fostered", "help_answered":
						print("  %02d:00 %s %s" % [Clock.hour(w.time), ev.kind, JSON.stringify(ev.data)])
			seen = w.events.size()
			var p: Dictionary = pc.ai.get("petition", {})
			if Asks.owns(String(p.get("kind", ""))):
				_answer(w, p, answer)
			elif not p.is_empty() and answer == "first":
				for o in Petitions.options(w, defs, p):
					if bool(o.can):
						Petitions.answer(w, defs, String(o.id))
						break
			_keep_pledge(w)
	var mean_read := 0.0
	for x in read_ms:
		mean_read += float(x) / read_ms.size()
	var mean_ask := 0.0
	for x in ask_ms:
		mean_ask += float(x) / maxi(1, ask_ms.size())
	print("SUMMARY %s: asks to the player %d, among villagers %d (%d yes); reading mean %.1f ms, worst %.1f; the worst minute of asking %.1f ms mean, worst %.1f" % [which.get_file(), asked_pc, asked_npc, npc_yes, mean_read, read_ms.max() if not read_ms.is_empty() else 0.0, mean_ask, ask_ms.max() if not ask_ms.is_empty() else 0.0])
	quit(0)


func _nm(w, id) -> String:
	var e = w.entities.get(int(id))
	return e.name if e != null else "?"


func _answer(w, p: Dictionary, how: String) -> void:
	var opts: Array = Petitions.options(w, defs, p)
	var pick := "no"
	if how == "first":
		for o in opts:
			if bool(o.can):
				pick = String(o.id)
				break
	print("    answered: %s" % pick)
	Petitions.answer(w, defs, pick)


## A "yes, I'll come" is kept at once off the map (the measurement is of the asking, not the walk).
func _keep_pledge(w) -> void:
	var pc = w.pc_entity()
	var pl: Dictionary = pc.ai.get("pledge", {})
	if pl.is_empty() or String(pl.kind) == "quarrel":
		return
	var e = w.entities.get(int(pl.get("who", -1)))
	if e == null or not e.alive:
		return
	for c in Sight.person_cases(w, defs, e):
		var a := Sight.able(w, defs, pc, c)
		if float(a.can) >= Sight.ABLE and Asks.help(w, defs, pc, c, String(a.how)):
			return


func _keep_well(w) -> void:
	var pc = w.pc_entity()
	if not pc.alive:
		return
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.health = 100.0
	pc.hp = pc.hp_max
	pc.in_break = false
