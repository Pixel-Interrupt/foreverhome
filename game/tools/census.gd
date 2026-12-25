extends SceneTree
## A long unattended play-through that counts what happens (0.22: eight builds went out
## untested by hand; this measures the numbers that were set blind). The player is on
## autopilot: friends with one person in each other place, walking a round between home,
## Brackenford and Eastmere, kept fed except for a hungry day now and then (to see who
## brings food). Invariants are checked daily. Prints a census every --every days and
## totals at the end.
##   godot --headless --path game --script res://tools/census.gd -- --days 240 --seed 3 [--every 60]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Far := preload("res://sim/systems/far.gd")
const Args := preload("res://tools/args.gd")

const HOME := Vector2i(52, 131)
const VILLAGE := Vector2i(203, 123)
const EAST := Vector2i(318, 126)

var defs: Defs
var w: World
var counts := {}
var seen := 0
var purged := 0
var detail := {"favour_to_pc": 0, "favour_npc": 0, "visit_with_present": 0, "raided_by_far_band": 0, "died": {}, "problems": 0}
var far_groups := {}
var by_place := {}   # place -> {process: rounds, raided, lost, alms}
var sleeps := {"fell_asleep": [], "collapsed": []}   # 0.43: sleep starts by the hour of the day (24 counts each)
var life := {"keep_casts": {}, "field_plans": {}, "churn": 0}   # 0.43: Keep casts and fields planned by season; a take put straight back
var _took := {}


func _initialize() -> void:
	var args := Args.parse()
	var days := int(args.get("days", "240"))
	var every := int(args.get("every", "60"))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	w = World.new()
	w.found(defs, int(args.get("seed", "1")), "2026-01-01T00:00:00Z")
	if args.has("from"):   # 0.31: carry on from an exported world (a player's, to see where it goes)
		var r = load("res://sim/save/codec.gd").from_dict(JSON.parse_string(FileAccess.get_file_as_string(String(args.from))), defs)
		w = r.world
		w._defs = defs
	var pc := w.pc_entity()
	# A friend in each other place, as a player a few weeks in would have.
	var friends := {}
	for id in w.entity_ids():
		if args.has("from"):
			break
		var e = w.entities[id]
		var home := Places.home_id(w, e)
		if e.kind == "person" and id != w.pc and home != "" and home != Places.home_id(w, pc) and not friends.has(home):
			friends[home] = e.name
			Social.form(w, "friend", pc.id, id)
			w.opinions[Vector2i(id, pc.id)] = 50.0
			w.opinions[Vector2i(pc.id, id)] = 50.0
	print("CENSUS seed %s, %d days; friends: %s" % [args.get("seed", "1"), days, friends])
	var t0 := Time.get_ticks_msec()
	for day in days:
		match day % 12:  # home 0-4, Brackenford 5-6, home 7-8, Eastmere 9-10, home 11
			5:
				Commands.apply(w, defs, {"type": "walk_to", "x": VILLAGE.x, "y": VILLAGE.y})
			7, 11:
				Commands.apply(w, defs, {"type": "walk_to", "x": HOME.x, "y": HOME.y})
			9:
				Commands.apply(w, defs, {"type": "walk_to", "x": EAST.x, "y": EAST.y})
		var hungry_day: bool = day % 15 == 3  # at home, going short, nothing to eat in the pack
		for h in 24:
			Sim.run(w, defs, Clock.HOUR)
			if not pc.alive:
				print("the player died on day %d" % day)
				_totals(day)
				quit(1)
				return
			for n in defs.ids("needs"):
				pc.needs[n] = 100.0
			pc.health = 100.0
			if hungry_day and h >= 8 and h <= 18:
				pc.needs["food"] = 30.0
				for st in pc.inventory.duplicate():
					if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
						w.ledger_change(st.item, -Inventory.take(pc.inventory, st.item, 999).qty)
			_tally()
		var problems := Invariants.check(w, defs)
		if not problems.is_empty():
			detail.problems += 1
			print("INVARIANT day %d: %s" % [day + 1, str(problems).left(300)])
		if (day + 1) % every == 0 or day + 1 == days:
			_census(day + 1, (Time.get_ticks_msec() - t0) / 1000.0)
	_totals(days)
	quit(0 if detail.problems == 0 else 1)


## Counts the events since the last look (the log is purged now and then: World.events_purged).
func _tally() -> void:
	if w.events_purged != purged:
		seen = maxi(0, seen - (w.events_purged - purged))
		purged = w.events_purged
	while seen < w.events.size():
		var ev: Dictionary = w.events[seen]
		seen += 1
		counts[ev.kind] = int(counts.get(ev.kind, 0)) + 1
		match ev.kind:
			"fell_asleep", "collapsed":
				if sleeps[ev.kind].is_empty():
					sleeps[ev.kind].resize(24)
					sleeps[ev.kind].fill(0)
				var hr := (int(ev.t) % Clock.DAY) / Clock.HOUR
				sleeps[ev.kind][hr] = int(sleeps[ev.kind][hr]) + 1
			"cast":
				if String(ev.data.get("spell", "")) == "keep":
					var sn := Clock.season(int(ev.t), defs.config.calendar)
					life.keep_casts[sn] = int(life.keep_casts.get(sn, 0)) + 1
			"planned":
				if String(ev.data.get("type", "")) == "field":
					var sn := Clock.season(int(ev.t), defs.config.calendar)
					life.field_plans[sn] = int(life.field_plans.get(sn, 0)) + 1
			"took":
				if ev.who.size() > 0:
					_took["%d|%s|%d" % [int(ev.who[0]), String(ev.data.get("item", "")), int(ev.data.get("from", -1))]] = [int(ev.t), int(ev.data.get("qty", 0))]
			"stored":
				if ev.who.size() > 0:
					var tk := "%d|%s|%d" % [int(ev.who[0]), String(ev.data.get("item", "")), int(ev.data.get("in", -1))]
					if _took.has(tk) and int(ev.t) - int(_took[tk][0]) <= Clock.HOUR and int(ev.data.get("qty", 0)) >= int(_took[tk][1]):
						life.churn += 1
					_took.erase(tk)
			"favour":
				if ev.who.size() > 1 and int(ev.who[1]) == w.pc:
					detail.favour_to_pc += 1
				elif int(ev.who[0]) != w.pc:
					detail.favour_npc += 1
			"visit":
				if not ev.data.get("brought", {}).is_empty():
					detail.visit_with_present += 1
			"died":
				var c := String(ev.data.get("cause", "?"))
				detail.died[c] = int(detail.died.get(c, 0)) + 1
				var e = w.entities.get(int(ev.who[0])) if ev.who.size() > 0 else null
				if e != null and e.kind == "person":  # each death, with what might explain it
					var needs := {}
					for nid in e.needs:
						needs[nid] = roundi(float(e.needs[nid]))
					var pcd: int = -1 if e.pos == null else int((Vector2(e.pos) - Vector2(w.pc_entity().pos)).length())
					print("  DEATH day %d %02d:00 %s (%s) of %s: home %s, tier %d, at %s (%d from the player), goal %s, needs %s, %s, carried food %d, weather %s" % [
							Clock.day(w.time), (w.time % Clock.DAY) / Clock.HOUR, e.name, "age %d" % int((w.time - e.born) / Clock.year_seconds(defs.config.calendar)), c,
							String(ev.data.get("home", Places.home_id(w, e))), e.tier, e.pos, pcd, e.ai.get("goal", "?"), needs,
							"sick" if not e.conditions.is_empty() else ("hurt" if not e.injuries.is_empty() else "well"),
							_food(e), str(w.weather).left(80)])
			"raided":
				var from := String(ev.data.get("place", ""))
				if from.begins_with("group:") and far_groups.has(int(from.substr(6))):
					detail.raided_by_far_band += 1
				var victim := String(ev.data.get("from", "?"))
				var taken := 0
				for it in ev.data.get("taken", {}):
					taken += int(ev.data.taken[it])
				by_place[victim] = by_place.get(victim, {})
				by_place[victim]["raided"] = int(by_place[victim].get("raided", 0)) + 1
				by_place[victim]["lost"] = int(by_place[victim].get("lost", 0)) + taken
			"alms":
				var to := String(ev.data.get("to", "?"))
				by_place[to] = by_place.get(to, {})
				by_place[to]["alms"] = int(by_place[to].get("alms", 0)) + 1
			"made":
				var maker = w.entities.get(int(ev.who[0])) if ev.who.size() > 0 else null
				if maker != null and maker.kind == "person":
					var home := Places.home_id(w, maker)
					var pid := String(ev.data.get("process", "?"))
					by_place[home] = by_place.get(home, {})
					by_place[home][pid] = int(by_place[home].get(pid, 0)) + 1
	for g in Far.far_bands(w):
		if not far_groups.has(g.id):
			far_groups[g.id] = Clock.day(w.time)


func _census(day: int, secs: float) -> void:
	var by_place := {}
	var people := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive:
			var home := Places.home_id(w, e)
			by_place[home if home != "" else "(none)"] = int(by_place.get(home if home != "" else "(none)", 0)) + 1
			if id != w.pc:
				people.append(e)
	# How the people think of each other, and of the player.
	var sum := 0.0
	var n := 0
	var warm := 0
	var cold := 0
	for a in people:
		for b in people:
			if a != b and Places.home_id(w, a) == Places.home_id(w, b):
				var o := Social.opinion(w, a.id, b.id)
				sum += o
				n += 1
				warm += 1 if o >= 30.0 else 0
				cold += 1 if o < 0.0 else 0
	var of_pc := []
	for a in people:
		of_pc.append(roundi(Social.opinion(w, a.id, w.pc)))
	of_pc.sort()
	var friends := 0
	for b in w.bonds:
		if b.type == "friend":
			friends += 1
	var seed := {}
	var crops := {}
	var stores := {}
	for s in w.structures:
		var place := String(w.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
		if s.has("storage"):
			var food := 0
			for st in s.storage:
				if "seed" in String(st.item):
					seed[place] = int(seed.get(place, 0)) + int(st.qty)
				if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					food += int(st.qty)
			stores[place] = int(stores.get(place, 0)) + food
		if Farming.is_field(defs, s):
			crops[place] = "%s%s" % [String(crops.get(place, "")), ("+" + String(s.crop.id).left(1)) if s.has("crop") else "+."]
	var far := []
	for p in w.far.get("places", []):
		far.append("%s %dp %dd%s" % [String(p.name).left(6), int(p.people), int(Far.food_days(p)), (" hungry%d" % int(p.hungry)) if int(p.hungry) > 0 else ""])
	var bands := []
	for g in Groups.groups(w):
		bands.append("%s(%d%s)" % [g.name, Groups.members(w, g).size(), " far" if g.ai.has("far") else ""])
	print("--- day %d (%.0f s) ---" % [day, secs])
	print("  people by home: %s" % [by_place])
	print("  neighbours' regard (same home): mean %.1f over %d pairs; %d%% at 30+, %d%% below 0; friend bonds %d" % [sum / maxf(1.0, n), n, roundi(100.0 * warm / maxf(1.0, n)), roundi(100.0 * cold / maxf(1.0, n)), friends])
	print("  regard for the player: %s" % [of_pc])
	print("  food in stores: %s; seed: %s; fields: %s" % [stores, seed, crops])
	print("  far: %s" % [far])
	print("  bands: %s" % [bands])


func _totals(days: int) -> void:
	var keys := ["visit", "favour", "gift", "lent_a_hand", "far_band", "band_formed", "disbanded", "raided", "raid_repelled", "joined", "left", "born", "died",
			"trader_came", "traded", "rumour", "sowed", "tended", "harvested", "crop_failed", "farming_came", "bond_formed", "bond_ended", "theft", "theft_found", "chatted", "offer_made", "fell_ill"]
	var line := PackedStringArray()
	for k in keys:
		if counts.has(k):
			line.append("%s %d" % [k, int(counts[k])])
	print("=== TOTALS over %d days ===" % days)
	print("  " + ", ".join(line))
	print("  favours to the player %d, between villagers %d; visits with a present %d; raids by a far band %d; far bands seen %d (first on day %s)" % [
			detail.favour_to_pc, detail.favour_npc, detail.visit_with_present, detail.raided_by_far_band, far_groups.size(), str(far_groups.values())])
	print("  deaths by cause: %s; invariant failures: %d" % [detail.died, detail.problems])
	for k in sleeps:   # 0.43: when people go to sleep (hour of the day: count)
		print("  %s by hour: %s" % [k, sleeps[k]])
	print("  keep casts by season %s; fields planned by season %s; takes put straight back %d" % [life.keep_casts, life.field_plans, life.churn])
	for place in by_place:
		print("  %s: %s" % [place, by_place[place]])
	var other := PackedStringArray()
	for k in counts:
		if not k in keys:
			other.append("%s %d" % [k, int(counts[k])])
	other.sort()
	print("  other events: " + ", ".join(other))


func _food(e) -> int:
	var n := 0
	for st in e.inventory:
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			n += int(st.qty)
	return n
