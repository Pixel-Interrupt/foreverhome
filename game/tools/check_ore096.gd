extends SceneTree
## 0.96: villagers chase ore tales (sim/systems/prospect.gd): a village with a smith and no ore near
## that hears a tale of ore sends a prospector (a `prospect` trip, or settled by the numbers far off
## and in a skip); a true tale is a deposit the village knows and digs, a false one is found out and
## dropped. tests/test_ore096.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or
## "FAILED n". `-- --only <name> ...` runs just those; `--playtest <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Prospect := preload("res://sim/systems/prospect.gd")
const Tales := preload("res://sim/systems/tales.gd")
const Trip := preload("res://sim/systems/trip.gd")
const News := preload("res://sim/systems/news.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const EventText := preload("res://view/event_text.gd")
const NewsText := preload("res://view/news_text.gd")
const UTC := "2026-12-20T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["a_true_tale_is_chased_and_mined", "a_false_tale_is_found_out", "far_and_skipped_prospectors",
			"never_the_players_household", "a_reload_mid_trip_goes_on_the_same", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _last(w: World, kind: String, k := "") -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == kind and (k == "" or String(w.events[i].data.get("k", "")) == k):
			return w.events[i]
	return {}


func _fed(people: Array) -> void:
	for e in people:
		for id in defs.ids("needs"):
			if e.needs.has(id):
				e.needs[id] = maxf(float(e.needs[id]), 80.0)


## A village (not the player's) with two or more people and no ore within the day's reach, made to
## want ore: its first grown member a smith, everyone a pickaxe. {pid, c} or {}.
func _village(w: World) -> Dictionary:
	var pc_home := Places.home_id(w, w.pc_entity())
	for p in w.map.places:
		var pid := String(p.id)
		if pid == pc_home or not w.place_ids.has(pid) or Places.members(w, pid).size() < 2:
			continue
		if int(Chronicle._supply_for(w, defs, p).get("mine_ore", 0)) > 0:
			continue
		var smith = null
		for m in Places.members(w, pid):
			if Trouble._grown(w, defs, m) and smith == null:
				smith = m
			Inventory.add(m.inventory, "pickaxe", 1)
			w.ledger_change("pickaxe", 1)
		if smith == null:
			continue
		smith.skills["smithing"] = 2.0
		return {"pid": pid, "c": Places.area(w, pid).get_center(), "place": p, "smith": smith}
	return {}


## The nearest deposit more than the day's reach from `c` (and within a tale's): (-1, -1) for none.
func _deposit(w: World, c: Vector2i, most := Tales.ORE_WITHIN) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := 1 << 30
	for d in Tales.deposits(w, defs):
		var dist := maxi(absi(d.x - c.x), absi(d.y - c.y))
		if dist > Chronicle.SUPPLY_RADIUS and dist <= most and dist < bd:
			best = d
			bd = dist
	return best


## Walkable open ground ~50 tiles from `c` with no ore within LOOK + 4.
func _false_spot(w: World, c: Vector2i) -> Vector2i:
	for i in 72:
		var ang := float(i) / 72.0 * TAU
		var p := c + Vector2i(roundi(cos(ang) * 50.0), roundi(sin(ang) * 50.0))
		if w.map.in_bounds(p) and w.map.walkable(p) and w.map.place_at(p).is_empty() and w.structure_at(p) == null and Prospect.ore_near(w, p, Prospect.LOOK + 4).x < 0:
			return p
	return Vector2i(-1, -1)


func _tell(w: World, pid: String, at: Vector2i, false_one: bool) -> void:
	var it := {"k": "ore", "p": News._nearest_place(w, at), "t": w.time, "x": at.x, "y": at.y}
	if false_one:
		it["f"] = 1
	for m in Places.members(w, pid):
		News.learn(w, m, it)


## The player well away from `c` (the hourly tier for the village).
func _pc_away(w: World, c: Vector2i) -> void:
	var pc = w.pc_entity()
	var best: Vector2i = pc.pos
	for p in w.map.places:
		var pc2: Vector2i = Places.area(w, String(p.id)).get_center()
		if maxi(absi(pc2.x - c.x), absi(pc2.y - c.y)) > maxi(absi(best.x - c.x), absi(best.y - c.y)):
			best = pc2
	pc.action = null
	pc.pos = Places.free_beside(w, Rect2i(best, Vector2i.ONE), best)
	Tiers.update(w, defs)


## Drives a prospector of `pid` (a trip or settled far) to its end: the trip_over, or {}.
func _drive(w: World, l, pid: String) -> Dictionary:
	if l.ai.has("prospect_far"):
		w.time = int(l.ai.prospect_far.back)
		Prospect.far_due(w, defs)
		return _last(w, "trip_over", "prospect")
	for h in 120:
		_fed([l])
		l.conditions.clear()
		Sim.run(w, defs, Clock.HOUR)
		var g = Trip.band_of(w, l)
		if g == null or String(Trip.state(g).get("k", "")) != "prospect":
			break
	var ev := _last(w, "trip_over", "prospect")
	return ev if not ev.is_empty() and int(ev.who[0]) == l.id else {}


# --- scenarios ------------------------------------------------------------------------------------

## A village with a smith and no ore near hears a true tale: a prospector sets out (a hashed day's
## chance), finds the ore, digs some, and the village knows the deposit; its people carry the true
## word of it; its smith's search for ore reaches it and they dig there; the day step counts it.
func a_true_tale_is_chased_and_mined() -> String:
	var w := _world()
	var v := _village(w)
	if v.is_empty():
		return "a village with no ore within the day's reach"
	var pid := String(v.pid)
	var dep := _deposit(w, v.c)
	if dep.x < 0:
		return "a deposit beyond the day's reach of %s" % pid
	_pc_away(w, v.c)
	var smith = v.smith
	var before: Vector2i = AI._nearest_tag_spot(w, defs, smith.pos, "ore", "mine_ore", smith)
	if before.x >= 0:
		return "no ore in reach before: %s" % [before]
	if not Prospect.wants_ore(w, defs, v.place):
		return "%s should want ore" % pid
	_tell(w, pid, dep, false)
	var l = null
	var d0 := Clock.day(w.time)
	for d in 60:
		l = Prospect.npc_day(w, defs)
		if l != null:
			break
		w.time += Clock.DAY
		_tell(w, pid, dep, false)   # (kept fresh)
	if l == null or Places.home_id(w, l) != pid:
		return "%s should send a prospector within 60 days: %s" % [pid, l]
	print("  (%s set out on day %d, tier %d)" % [l.name, Clock.day(w.time) - d0, l.tier])
	var out := _last(w, "trip_out", "prospect")
	print("  (" + EventText.told(out, w, defs) + ")")
	if not Prospect.out_from(w, pid):
		return "a prospector out from %s" % pid
	var over := _drive(w, l, pid)
	if over.is_empty() or String(over.data.get("outcome", "")) != "found":
		return "the prospector should find the ore: %s" % [over]
	print("  (" + EventText.told(over, w, defs) + ")")
	if not Prospect.knows(w, pid, dep, Prospect.LOOK + 1):
		return "%s should know the deposit at %s: %s" % [pid, dep, Prospect.known(w, pid)]
	var told := 0
	for m in Places.members(w, pid):
		for it in m.ai.get("news", []):
			if String(it.get("k", "")) == "ore" and int(it.get("v", 0)) == 1 and int(it.x) == dep.x and int(it.y) == dep.y:
				told += 1
	if told == 0:
		return "the village carries the true word of the ore"
	var piece := {}
	for it in Places.members(w, pid)[0].ai.get("news", []):
		if String(it.get("k", "")) == "ore" and int(it.get("v", 0)) == 1:
			piece = it
	print("  (" + NewsText.words(w, defs, piece, w.pc_entity()) + ")")
	# 1.6 (rumour_from_where): how far and which way from home by its name, never "of home"
	var told_as := NewsText.words(w, defs, piece, w.pc_entity())
	var from_home := RegEx.create_from_string("[0-9]+ hours? [a-z-]+ of " + Places.mid(w, Places.home_id(w, w.pc_entity())))
	if told_as.contains("of home") or (not told_as.contains("close by") and from_home.search(told_as) == null):
		return "the way there should be told from home by its name: " + told_as
	if int(over.data.get("ore", 0)) > 0:
		print("  (dug %d ore)" % int(over.data.ore))
	# the smith goes for ore there: the spot search reaches the deposit
	smith.pos = Places.free_beside(w, Rect2i(v.c, Vector2i.ONE), v.c)
	var spot: Vector2i = AI._nearest_tag_spot(w, defs, smith.pos, "ore", "mine_ore", smith)
	if spot.x < 0 or maxi(absi(spot.x - dep.x), absi(spot.y - dep.y)) > Prospect.KNOWN_NEAR + Prospect.LOOK + 2:
		return "the smith's search should reach the deposit at %s: %s" % [dep, spot]
	if not AI.aim_process(w, defs, smith, "mining") in ["mine_ore", "quarry_stone"]:   # (1.6: digging is mining's, not smithing's)
		return "a miner practising with a pickaxe digs: %s" % AI.aim_process(w, defs, smith, "mining")
	var ore0 := Inventory.count(smith.inventory, "iron_ore")
	for h in 6:   # (the hourly tier's pursue_aim arm: the spot, then the hour's work there)
		var s2: Vector2i = AI._nearest_tag_spot(w, defs, smith.pos, "ore", "mine_ore", smith)
		if s2.x >= 0:
			Tiers._work_hour(w, defs, smith, "mine_ore", s2)
	if Inventory.count(smith.inventory, "iron_ore") <= ore0:
		return "the smith should dig ore at the deposit"
	print("  (%s dug %d ore at %s)" % [smith.name, Inventory.count(smith.inventory, "iron_ore") - ore0, smith.pos])
	if int(Chronicle._supply_for(w, defs, v.place).get("mine_ore", 0)) <= 0:
		return "the day step counts the known deposit's ore"
	if Prospect.wants_ore(w, defs, v.place):
		return "a village that knows a deposit wants no more"
	return _problems(w)


## A false tale: the prospector finds nothing; the tale is dropped from the village; the word of it
## is carried, and a village that hears it won't send to the same spot.
func a_false_tale_is_found_out() -> String:
	var w := _world()
	var v := _village(w)
	if v.is_empty():
		return "a village"
	var pid := String(v.pid)
	var at := _false_spot(w, v.c)
	if at.x < 0:
		return "a spot for a false tale"
	_pc_away(w, v.c)
	_tell(w, pid, at, true)
	var l = null
	for m in Places.members(w, pid):
		if m != v.smith and Trouble._grown(w, defs, m):
			l = m
	l = l if l != null else v.smith
	l.action = null
	if not Prospect.start_npc(w, defs, l, "ore:%d,%d" % [at.x, at.y]) and not Prospect.settle_far(w, defs, l, {"x": at.x, "y": at.y, "p": ""}):
		return "the prospector sets out"
	var over := _drive(w, l, pid)
	if over.is_empty() or String(over.data.get("outcome", "")) != "nothing":
		return "found out: %s" % [over]
	print("  (" + EventText.told(over, w, defs) + ")")
	for m in Places.members(w, pid):
		for it in m.ai.get("news", []):
			if String(it.get("k", "")) == "ore" and int(it.get("x", -1)) == at.x and int(it.get("y", -1)) == at.y:
				return "%s still carries the false tale" % m.name
	if Prospect.known(w, pid).size() > 0:
		return "no deposit learned from a false tale"
	# the word of it: carried at home, and it stops another village that hears both
	Sim.run(w, defs, 2 * Clock.HOUR)   # (the news hour)
	var word := {}
	for m in Places.members(w, pid):
		for it in m.ai.get("news", []):
			if String(it.get("k", "")) == "trip" and String(it.get("o", "")) == "prospect" and int(it.get("x", -1)) == at.x:
				word = it
	if word.is_empty():
		return "the word that nothing was found is carried at home"
	print("  (" + NewsText.words(w, defs, word, w.pc_entity()) + ")")
	var other = null
	for p in w.map.places:
		if String(p.id) != pid and not Places.members(w, String(p.id)).is_empty() and String(p.id) != Places.home_id(w, w.pc_entity()):
			other = Places.members(w, String(p.id))[0]
			break
	if other != null:
		News.learn(w, other, {"k": "ore", "p": News._nearest_place(w, at), "t": w.time, "x": at.x, "y": at.y, "f": 1})
		if Prospect.tales_of(w, defs, other).is_empty():
			return "carrying only the tale, %s would go" % other.name
		News.learn(w, other, word)
		if not Prospect.tales_of(w, defs, other).filter(func(it): return int(it.x) == at.x and int(it.y) == at.y).is_empty():
			return "%s heard it was false: won't go" % other.name
	return _problems(w)


## Tier 3 or a skip: settled by the numbers. Far: away the road's days, none other sent from the
## village meanwhile, the result landing when due; in a skip at once; a trip out when a skip begins
## is settled.
func far_and_skipped_prospectors() -> String:
	var w := _world()
	var v := _village(w)
	if v.is_empty():
		return "a village"
	var pid := String(v.pid)
	var dep := _deposit(w, v.c)
	if dep.x < 0:
		return "a deposit"
	_tell(w, pid, dep, false)
	var l = null
	for m in Places.members(w, pid):
		if Trouble._grown(w, defs, m) and l == null:
			l = m
	var it := {"k": "ore", "p": News._nearest_place(w, dep), "x": dep.x, "y": dep.y}
	if not Prospect.settle_far(w, defs, l, it):
		return "settle_far"
	if not l.ai.has("prospect_far") or not Prospect.out_from(w, pid):
		return "away, settled by the numbers"
	var back := int(l.ai.prospect_far.back)
	print("  (away %d days)" % ((back - w.time) / Clock.DAY))
	for d in 3:
		var s = Prospect.npc_day(w, defs)
		if s != null and Places.home_id(w, s) == pid:
			return "one out from a village at a time"
	w.time = back - Clock.HOUR
	Prospect.far_due(w, defs)
	if not l.ai.has("prospect_far"):
		return "not before it is due"
	w.time = back
	Prospect.far_due(w, defs)
	if l.ai.has("prospect_far") or Prospect.out_from(w, pid):
		return "due, it lands"
	var over := _last(w, "trip_over", "prospect")
	print("  (" + EventText.told(over, w, defs) + ")")
	if String(over.get("data", {}).get("outcome", "")) != "found" or not Prospect.knows(w, pid, dep, Prospect.LOOK + 1):
		return "the far prospector's find lands: %s" % [over]
	# a skip: at once
	var w2 := _world()
	var v2 := _village(w2)
	var at := _false_spot(w2, v2.c)
	_tell(w2, String(v2.pid), at, true)
	w2.skipping = true
	Prospect.settle_far(w2, defs, v2.smith, {"x": at.x, "y": at.y, "p": ""})
	w2.skipping = false
	if v2.smith.ai.has("prospect_far") or String(_last(w2, "trip_over", "prospect").get("data", {}).get("outcome", "")) != "nothing":
		return "in a skip it lands at once, found out"
	# a trip out when a skip begins
	var w3 := _world()
	var v3 := _village(w3)
	var dep3 := _deposit(w3, v3.c)
	_tell(w3, String(v3.pid), dep3, false)
	v3.smith.action = null
	if not Prospect.start_npc(w3, defs, v3.smith, "ore:%d,%d" % [dep3.x, dep3.y]):
		return "start_npc"
	Trip.settle_all(w3, defs)
	if Trip.band_of(w3, v3.smith) != null or String(_last(w3, "trip_over", "prospect").get("data", {}).get("outcome", "")) != "found":
		return "a skip settles the trip by the numbers: %s" % [_last(w3, "trip_over", "prospect")]
	print("  (skipped: %s)" % EventText.told(_last(w3, "trip_over", "prospect"), w3, defs))
	return ""


## The player's household never sends one; the player may lead a Prospect band to a tale they carry,
## and their home then knows the deposit.
func never_the_players_household() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var dep := _deposit(w, Places.area(w, home).get_center())
	if dep.x < 0:
		dep = Tales.deposits(w, defs)[0]
	for m in Places.members(w, home):
		m.skills["smithing"] = 2.0
	_tell(w, home, dep, false)
	var hp := {}
	for p in w.map.places:
		if String(p.id) == home:
			hp = p
	print("  (home wants ore: %s)" % Prospect.wants_ore(w, defs, hp))
	for d in 60:
		var l = Prospect.npc_day(w, defs)
		if l != null and Places.home_id(w, l) == home:
			return "%s of the player's household was sent" % l.name
		w.time += Clock.DAY
		_tell(w, home, dep, false)
	var rows := Trip.targets(w, defs, pc, "prospect")
	if rows.is_empty():
		return "the player carrying the tale can lead a Prospect band to it"
	if Commands.apply(w, defs, {"type": "trip_set", "k": "prospect", "to": String(rows[0].to)}) != "":
		return "trip_set"
	pc.action = null
	if Commands.apply(w, defs, {"type": "set_out"}) != "":
		return "set_out"
	var g = Trip.band_of(w, pc)
	var tr: Dictionary = Trip.state(g)
	pc.pos = Vector2i(int(tr.x), int(tr.y))
	Tiers.update(w, defs)
	Sim.run(w, defs, 60)
	var over := _last(w, "trip_over", "prospect")
	if over.is_empty() or Trip.band_of(w, pc) != null:
		return "the player's prospect ends at the spot: %s" % [tr]
	print("  (" + EventText.told(over, w, defs) + ")")
	var want := "found" if Prospect.ore_near(w, Prospect.spot_of(String(rows[0].to))).x >= 0 else "nothing"
	if String(over.data.outcome) != want:
		return "the outcome is the ground's: %s" % [over.data]
	if want == "found" and Prospect.known(w, home).is_empty():
		return "the player's home knows the deposit"
	return _problems(w)


## Saved mid-trip and loaded, the prospector goes on the same.
func a_reload_mid_trip_goes_on_the_same() -> String:
	var w := _world()
	var v := _village(w)
	var dep := _deposit(w, v.c)
	_pc_away(w, v.c)
	_tell(w, String(v.pid), dep, false)
	v.smith.action = null
	if not Prospect.start_npc(w, defs, v.smith, "ore:%d,%d" % [dep.x, dep.y]):
		return "start_npc"
	var g = Trip.band_of(w, v.smith)
	Sim.run(w, defs, Clock.HOUR)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	Sim.run(w, defs, 6 * Clock.HOUR)
	Sim.run(w2, defs, 6 * Clock.HOUR)
	var a: Dictionary = Codec.to_dict(w, defs, "t")
	var b: Dictionary = Codec.to_dict(w2, defs, "t")
	a.erase("saved_at_utc")
	b.erase("saved_at_utc")
	if Codec.to_json(a) != Codec.to_json(b):
		return "the reloaded world went another way (trip %s vs %s)" % [Trip.state(w.entities[g.id]) if w.entities.has(g.id) else {},
				Trip.state(w2.entities[g.id]) if w2.entities.has(g.id) else {}]
	return ""


## The designer's world: loads, says who would chase which tale, sends one where it can, runs two
## days with no new invariant problems, and round-trips.
func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var raw = JSON.parse_string(f.get_as_text())
	var r := Codec.from_dict(raw, defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var before := Invariants.check(w, defs).size()
	var wanting := []
	var tales := 0
	for p in w.map.places:
		if not w.place_ids.has(String(p.id)):
			continue
		if Prospect.wants_ore(w, defs, p):
			wanting.append(Places.label(w, String(p.id)))
		for m in Places.members(w, String(p.id)):
			tales += m.ai.get("news", []).filter(func(it): return String(it.get("k", "")) == "ore").size()
	print("  (villages wanting ore: %s; ore tales carried: %d; deposits on the map: %d)" % [wanting, tales, Tales.deposits(w, defs).size()])
	# a wanting village (not the player's) told a true tale of the nearest deposit beyond its reach, as
	# Tales would: its prospector sets out on the real world and comes back with the answer
	var pc_home := Places.home_id(w, w.pc_entity())
	var sent = null
	for p in w.map.places:
		var pid := String(p.id)
		if pid == pc_home or not w.place_ids.has(pid) or not Prospect.wants_ore(w, defs, p):
			continue
		var dep := _deposit(w, Places.area(w, pid).get_center(), 1 << 20)   # (the word of a find travels: any distance)
		var l = Lazy.l("res://sim/systems/seek.gd").seeker_of(w, defs, pid)
		if dep.x < 0 or l == null:
			print("  (%s: deposit %s, prospector %s)" % [Places.label(w, pid), dep, l.name if l != null else "none free"])
			continue
		_tell(w, pid, dep, false)
		l.action = null
		if Prospect.start_npc(w, defs, l, "ore:%d,%d" % [dep.x, dep.y]) or Prospect.settle_far(w, defs, l, {"x": dep.x, "y": dep.y, "p": News._nearest_place(w, dep)}):
			sent = l
			print("  (%s of %s sent to %s, tier %d)" % [l.name, Places.label(w, pid), dep, l.tier])
			break
	var t0 := Time.get_ticks_msec()
	for d in 10:
		Prospect.npc_day(w, defs)
	print("  (ten days' asking: %d ms; prospectors out: %d)" % [Time.get_ticks_msec() - t0, Trip.trips(w).filter(func(g): return String(Trip.state(g).get("k", "")) == "prospect").size() + w.entities[w.homestead].ai.get("prospect_far", []).size()])
	Sim.run(w, defs, 2 * Clock.DAY)
	for ev in w.events:
		if String(ev.data.get("k", "")) == "prospect" and String(ev.kind) in ["trip_out", "trip_over"]:
			print("    " + EventText.told(ev, w, defs))
	if sent != null:
		if sent.ai.has("prospect_far"):
			w.time = maxi(w.time, int(sent.ai.prospect_far.back))
			Prospect.far_due(w, defs)
		var over := {}
		for ev in w.events:   # (theirs: another village's prospector may be home later)
			if String(ev.kind) == "trip_over" and String(ev.data.get("k", "")) == "prospect" and int(ev.who[0]) == sent.id:
				over = ev
		if over.is_empty():
			return "%s's prospect should be over within two days: %s" % [sent.name, Trip.state(Trip.band_of(w, sent)) if Trip.band_of(w, sent) != null else {}]
		print("  (" + EventText.told(over, w, defs) + ")")
	var after := Invariants.check(w, defs)
	if after.size() > before:
		return "new invariant problems: %s" % [after]
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r2.world == null:
		return "didn't round-trip"
	return ""
