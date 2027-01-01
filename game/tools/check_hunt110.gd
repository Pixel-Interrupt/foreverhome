extends SceneTree
## 1.1 Hunting & Foraging, pieces 2-4 (docs/HUNTING_FORAGING_110.md; the ledger's hf_tracks,
## hf_fish_traps, hf_nets):
##  - Tracks (systems/tracks.gd): Do → Look for tracks in the woods; footprints toward the nearest game
##    for an hour, further and named for a better hunter; nothing drawn from world.rng; kept as whole
##    numbers that reload as they were; a band's good hunter reads the ground further too.
##  - Fish traps (systems/snares.gd's second kind): set on the bank by open water; they fill like a
##    snare (a catch, an otter, spoiling); a housemate sees to the player's on the morning round;
##    villagers keep their own where there is water about home.
##  - Nets (systems/tools.gd: an aid in the rods' family): more fish a round; the order a fisher
##    takes them up; fishers' households make them (from reeds), and a fishing trip packs one.
## tests/test_hunt110.py runs it.
##   godot --headless --path game --script res://tools/check_hunt110.gd -- [--only a,b]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Work := preload("res://sim/systems/work.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const TripKit := preload("res://sim/systems/trip_kit.gd")
var EventText = load("res://view/event_text.gd")   # (loaded: a fish trap's words take an argument the old code's don't)
const TileArt := preload("res://view/tile_art.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const TRACKS := "res://sim/systems/tracks.gd"
const FISH := "fish_trap"

var defs: Defs
var Tracks = null
# (loaded, not preloaded: the old code's snares and tools take fewer arguments, and a check that
# fails to parse there says nothing about which piece is missing)
var Snares = load("res://sim/systems/snares.gd")
var Tools = load("res://sim/systems/tools.gd")


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Tracks = load(TRACKS) if ResourceLoader.exists(TRACKS) else null
	var args := Args.parse()
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["tracks_lead_to_the_nearest_game", "a_better_hunter_reads_further_and_knows_the_beast", "tracks_only_in_the_woods_and_one_round",
			"tracks_draw_nothing_and_reload_as_they_were", "old_tracks_lead_to_where_the_game_is", "a_band_hunter_reads_the_ground_further",
			"a_fish_trap_is_set_on_the_bank", "a_fish_trap_fills_like_a_snare", "a_housemate_sees_to_the_players_fish_trap",
			"villagers_keep_fish_traps_by_the_water",
			"a_net_brings_more_fish_a_round", "the_rods_and_the_net_in_order", "a_fishing_household_knots_a_net", "a_fishing_trip_packs_the_net",
			"the_pictures_and_the_words"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # a summer morning
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _strip(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _far_from_places(w: World, p: Vector2i, d: int) -> bool:
	for pl in w.map.places:
		if Places.area(w, String(pl.id)).grow(d).has_point(p):
			return false
	return true


## No wild beast anywhere (the ferals and whatever came at founding), so a test puts its own.
func _no_beasts(w: World) -> void:
	for id in w.entity_ids().duplicate():
		var e = w.entities.get(id)
		if e != null and e.kind == "animal" and int(e.owner) < 0:
			Animals.remove(w, e)


## A woods tile far from every place with woods `r` about it each way.
func _deep_woods(w: World, r: int) -> Vector2i:
	for y in range(r + 2, w.map.height - r - 2, 3):
		for x in range(r + 2, w.map.width - r - 2, 3):
			var p := Vector2i(x, y)
			if not _far_from_places(w, p, 30) or w.structure_at(p) != null:
				continue
			var ok := true
			for dy in [-r, 0, r]:
				for dx in [-r, 0, r]:
					var q := p + Vector2i(dx, dy)
					if w.map.terrain_at(q) != "forest" or not w.map.walkable(q):
						ok = false
			if ok:
				return p
	return Vector2i(-1, -1)


## Bank tiles (open water about them) far from every place, `apart` tiles apart.
func _banks(w: World, n: int, apart: int, least := 0.5) -> Array:
	var out := []
	for y in range(2, w.map.height - 2):
		for x in range(2, w.map.width - 2):
			var p := Vector2i(x, y)
			if not w.map.walkable(p) or Snares.ground(w, p, FISH) < least or w.structure_at(p) != null or not _far_from_places(w, p, 20):   # (1.3: a bank, stood on: the water itself works too now)
				continue
			var near := false
			for q in out:
				if maxi(absi(q.x - p.x), absi(q.y - p.y)) < apart:
					near = true
					break
			if near:
				continue
			out.append(p)
			if out.size() >= n:
				return out
	return out


func _problems(w: World) -> String:
	var bad := []
	for b in Invariants.check(w, defs):
		if not String(b).contains("workshop"):
			bad.append(b)
	return "" if bad.is_empty() else "invariants: %s" % str(bad.slice(0, 3))


func _reload(w: World) -> World:
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	if r.get("world") == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	return w2


## The player in deep woods, nothing wild about, hunting at `level`; and a beast of `kind` `off` tiles east.
func _tracker(level: float, kind := "", off := 0) -> Array:
	var w := _world()
	var pc := w.pc_entity()
	_no_beasts(w)
	var spot := _deep_woods(w, maxi(3, off))
	if spot.x < 0:
		return [w, pc, null]
	pc.pos = spot
	pc.skills["hunting"] = level
	var beast = null
	if kind != "":
		beast = Animals.spawn_at(w, defs, kind, spot + Vector2i(off, 0))
	return [w, pc, beast]


func _look(w: World, pc) -> Dictionary:
	if not defs.has("processes", "look_for_tracks"):
		return {"why": "no Look for tracks in the data"}
	var c: Dictionary = Work.check(w, defs, pc, "look_for_tracks")
	if c.why != "":
		return {"why": c.why}
	Work._complete(w, defs, pc, "look_for_tracks", c.source)
	return {"t": pc.ai.get("tracks", {})}


# --- tracks ---------------------------------------------------------------------------------------

func tracks_lead_to_the_nearest_game() -> String:
	if Tracks == null:
		return "no tracks system"
	var got := _tracker(0.0, "deer", 9)
	var w: World = got[0]
	var pc = got[1]
	if got[2] == null:
		return "no deep woods to test in"
	var far = Animals.spawn_at(w, defs, "rabbit", pc.pos + Vector2i(-11, 0))   # a second, further off
	var r := _look(w, pc)
	if r.has("why"):
		return "looking: " + String(r.why)
	var t: Dictionary = r.t
	if t.is_empty() or int(t.tx) != got[2].pos.x or int(t.ty) != got[2].pos.y or int(t.fresh) != 1:
		return "fresh tracks to the nearer beast (the deer at %s): %s" % [got[2].pos, t]
	if int(t.until) != w.time + Clock.HOUR or int(t.x) != pc.pos.x or int(t.y) != pc.pos.y:
		return "kept for an hour from where they looked: %s" % [t]
	if String(t.k) != "":
		return "an unskilled hunter can't tell what made them: %s" % t.k
	var marks: Array = Tracks.marks(t)
	if marks.is_empty() or marks.size() > Tracks.MARKS:
		return "a few footprints to draw: %d" % marks.size()
	for m in marks:
		var q: Vector2i = m[0]
		if q.x <= pc.pos.x or q.x >= got[2].pos.x or absi(q.y - pc.pos.y) > 0:
			return "the footprints run from the looker toward the deer: %s" % q
	if not w.events.any(func(ev): return ev.kind == "tracks_found"):
		return "said with tracks_found"
	var said: String = Tracks.words(defs, t)
	if not said.begins_with("Fresh tracks, heading east"):
		return "the words: '%s'" % said
	var ev = w.events.filter(func(ev): return ev.kind == "tracks_found").back()
	if EventText.sentence(ev, w, defs).strip_edges() == "":
		return "the event has words"
	if Tracks.now(w, pc).is_empty():
		return "the tracks are there now"
	w.time += Clock.HOUR
	if not Tracks.now(w, pc).is_empty():
		return "gone after the hour"
	if far == null:
		return "the rabbit"
	return _problems(w)


func a_better_hunter_reads_further_and_knows_the_beast() -> String:
	if Tracks == null:
		return "no tracks system"
	var low := _tracker(0.0, "deer", 30)
	if low[2] == null:
		return "no deep woods to test in"
	var r := _look(low[0], low[1])
	if r.has("why"):
		return "looking: " + String(r.why)
	if not r.t.is_empty() and int(r.t.get("fresh", 0)) == 1:
		return "an unskilled hunter (reach %d) doesn't see the deer 30 tiles off" % Tracks.reach(defs, low[1])
	var high := _tracker(30.0, "deer", 30)
	r = _look(high[0], high[1])
	if r.has("why"):
		return "looking: " + String(r.why)
	var t: Dictionary = r.t
	if t.is_empty() or int(t.get("fresh", 0)) != 1 or int(t.tx) != high[2].pos.x:
		return "a practised hunter (reach %d) finds it: %s" % [Tracks.reach(defs, high[1]), t]
	if String(t.k) != "deer":
		return "and knows it was a deer: '%s'" % t.k
	if not Tracks.words(defs, t).begins_with("Fresh deer tracks"):
		return "the words: '%s'" % Tracks.words(defs, t)
	if Tracks.reach(defs, high[1]) <= Tracks.reach(defs, low[1]) or Tracks.reach(defs, high[1]) > Tracks.REACH_MOST:
		return "reach grows with hunting, to a limit"
	return ""


func tracks_only_in_the_woods_and_one_round() -> String:
	if not defs.has("processes", "look_for_tracks"):
		return "no Look for tracks in the data"
	var w := _world()
	var pc := w.pc_entity()
	_no_beasts(w)
	var spot := _deep_woods(w, 3)
	pc.pos = spot
	if not Work.placed(w, defs, pc, "look_for_tracks") or Work.check(w, defs, pc, "look_for_tracks").why != "":
		return "offered in the woods (%s)" % Work.check(w, defs, pc, "look_for_tracks").why
	var water := _banks(w, 1, 1)
	if not water.is_empty():
		var p: Vector2i = water[0]
		var open := true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if w.map.has_tag(p + Vector2i(dx, dy), "forest"):
					open = false
		if open:
			pc.pos = p
			if Work.check(w, defs, pc, "look_for_tracks").why == "":
				return "not on open ground by the water"
	pc.pos = spot
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	var err: String = Commands.apply(w, defs, {"type": "work", "process": "look_for_tracks", "repeat": true})
	if err != "":
		return "start: " + err
	for i in 8:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		if pc.action == null:
			break
	if pc.action != null:
		return "a look is one round, then it ends (%s)" % [pc.action]
	if w.events.filter(func(ev): return ev.kind in ["tracks_found", "tracks_none"]).size() != 1:
		return "one look, said once"
	if w.events.any(func(ev): return ev.kind == "work_stopped"):
		return "it ends quietly, no 'stopped'"
	return ""


func tracks_draw_nothing_and_reload_as_they_were() -> String:
	if Tracks == null:
		return "no tracks system"
	var got := _tracker(12.0, "rabbit", 7)
	var w: World = got[0]
	var pc = got[1]
	if got[2] == null:
		return "no deep woods"
	var st = w.rng.state
	var r := _look(w, pc)
	if r.has("why"):
		return "looking: " + String(r.why)
	if w.rng.state != st:
		return "a look draws nothing from the world's chance"
	var t: Dictionary = pc.ai.get("tracks", {})
	for k in t:
		if not (t[k] is int or t[k] is String):
			return "kept as whole numbers and words: %s is %s" % [k, typeof(t[k])]
	var w2 := _reload(w)
	if w2 == null:
		return "didn't reload"
	var t2: Dictionary = w2.pc_entity().ai.get("tracks", {})
	if JSON.stringify(t, "", true) != JSON.stringify(t2, "", true):
		return "reloaded the same: %s against %s" % [t, t2]
	if Tracks.marks(Tracks.now(w2, w2.pc_entity())).size() != Tracks.marks(t).size():
		return "the reloaded tracks draw the same"
	# the same world looks the same way twice
	var again := _tracker(12.0, "rabbit", 7)
	_look(again[0], again[1])
	if JSON.stringify(again[1].ai.get("tracks", {}), "", true) != JSON.stringify(t, "", true):
		return "the same world gives the same tracks"
	return ""


func old_tracks_lead_to_where_the_game_is() -> String:
	if Tracks == null:
		return "no tracks system"
	var got := _tracker(10.0)
	var w: World = got[0]
	var pc = got[1]
	if pc.pos == null or w.map.terrain_at(pc.pos) != "forest":
		return "no deep woods"
	var r := _look(w, pc)
	if r.has("why"):
		return "looking: " + String(r.why)
	var t: Dictionary = r.t
	if t.is_empty():
		return "with no beast about, the land's own game still leaves tracks in deep woods"
	if int(t.fresh) != 0 or String(t.k) == "":
		return "old tracks, and a hunter knows what of: %s" % t
	if maxi(absi(int(t.tx) - pc.pos.x), absi(int(t.ty) - pc.pos.y)) > Tracks.reach(defs, pc):
		return "they lead somewhere in reach"
	if not Tracks.words(defs, t).begins_with("Old "):
		return "the words: '%s'" % Tracks.words(defs, t)
	return ""


func a_band_hunter_reads_the_ground_further() -> String:
	if Tracks == null:
		return "no tracks system"
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["hunting"] = 0.0
	if Tracks.extra(defs, pc) != 0:
		return "an unskilled hunter reads no further than a band hunter always did"
	pc.skills["hunting"] = 20.0
	if Tracks.extra(defs, pc) <= 0:
		return "a practised one reads further"
	var src := FileAccess.get_file_as_string("res://sim/systems/trip.gd")
	if not src.contains("tracks.gd\").extra(defs, e)"):
		return "the band's hunt reads it"
	return ""


# --- fish traps -----------------------------------------------------------------------------------

func a_fish_trap_is_set_on_the_bank() -> String:
	if not defs.has("structures", FISH) or not defs.has("processes", "set_fish_trap"):
		return "no fish trap in the data"
	var w := _world()
	var pc := w.pc_entity()
	var banks := _banks(w, 1, 1)
	if banks.is_empty():
		return "no bank to test on"
	var bank: Vector2i = banks[0]
	pc.pos = bank
	_strip(w, pc.inventory, FISH)
	if Work.placed(w, defs, pc, "set_fish_trap"):
		return "not offered with none carried"
	_give(w, pc.inventory, FISH, 1)
	if not Work.placed(w, defs, pc, "set_fish_trap") or Work.check(w, defs, pc, "set_fish_trap").why != "":
		return "offered and allowed on the bank (%s)" % Work.check(w, defs, pc, "set_fish_trap").why
	var woods := _deep_woods(w, 2)
	pc.pos = woods
	var why: String = Work.check(w, defs, pc, "set_fish_trap").why
	if not why.contains("water"):
		return "away from water it is refused: '%s'" % why
	pc.pos = bank
	var led := int(w.ledger.get(FISH, 0))
	Work._complete(w, defs, pc, "set_fish_trap", null)
	var all: Array = Snares.all(w, FISH)   # 1.3 (fish_trap_water): into the water beside them, not where they stand
	var s = all[0] if all.size() == 1 and Snares._open(w, Snares.pos_of(all[0])) and maxi(absi(Snares.pos_of(all[0]).x - bank.x), absi(Snares.pos_of(all[0]).y - bank.y)) == 1 else null
	if s == null or String(s.type) != FISH or Inventory.count(pc.inventory, FISH) != 0 or int(w.ledger.get(FISH, 0)) != led - 1:
		return "set: a fish trap in the water beside them, out of the pack and the ledger"
	if Snares.state(s) != "set" or int(s.get("by", -1)) != pc.id:
		return "set, and theirs"
	if not Snares.all(w).is_empty():
		return "a fish trap isn't a snare"
	if Work.placed(w, defs, pc, "collect_snare") or Work.placed(w, defs, pc, "reset_snare"):
		return "the snare work doesn't offer itself at a fish trap"
	if not Work.placed(w, defs, pc, "collect_fish_trap"):
		return "taking it up is offered beside it"
	var ev = w.events.filter(func(e): return e.kind == "snare_set").back()
	if String(ev.data.get("trap", "")) != FISH or not EventText.sentence(ev, w, defs).contains("fish trap"):
		return "said as a fish trap: '%s'" % EventText.sentence(ev, w, defs)
	return _problems(w)


func a_fish_trap_fills_like_a_snare() -> String:
	if not defs.has("structures", FISH):
		return "no fish trap in the data"
	var w := _world()
	var pc := w.pc_entity()
	var banks := _banks(w, 12, 6)
	if banks.size() < 4:
		return "too few banks to test on (%d)" % banks.size()
	var traps := []
	for p in banks:
		traps.append(Snares._raise(w, defs, p, pc.id, Places.home_id(w, pc), FISH))
	if Snares.day_chance(w, defs, traps[0]) <= 0.0:
		return "a set trap has a chance of fish in summer"
	var caught := 0
	Snares.tally.clear()
	for d in 6:
		w.time += Clock.DAY
		Snares.day(w, defs)
	for s in traps:
		if Snares.state(s) != "set":
			caught += 1
	if caught == 0 or int(Snares.tally.get("fish_caught", 0)) + int(Snares.tally.get("fish_broke", 0)) == 0:
		return "some fill in six days (%s)" % Snares.tally
	if int(Snares.tally.get("caught", 0)) != 0:
		return "counted as fish, not rabbits: %s" % Snares.tally
	# one holding fish, emptied
	var s: Dictionary = traps[0]
	s["sprung"] = "fish"
	s["snared"] = w.time
	pc.pos = Snares.pos_of(s)
	_strip(w, pc.inventory, "raw_fish")
	if not Work.placed(w, defs, pc, "reset_fish_trap"):
		return "emptying is offered beside one holding fish"
	Work._complete(w, defs, pc, "reset_fish_trap", null)
	if Inventory.count(pc.inventory, "raw_fish") != 3 or Snares.state(s) != "set":
		return "emptied: three fish into the pack, staked again (%d, %s)" % [Inventory.count(pc.inventory, "raw_fish"), Snares.state(s)]
	if not Snares.words(w, defs, s).begins_with("set"):
		return "its words"
	# left lying, an otter or it spoils
	s["sprung"] = "fish"
	s["snared"] = w.time
	var lost := ""
	for d in 4:
		w.time += Clock.DAY
		Snares.day(w, defs)
		if not Snares.holds(s):
			lost = Snares.state(s)
			break
	if not lost in ["otter", "spoiled"]:
		return "a catch left goes to an otter or spoils: '%s'" % lost
	if Snares.words(w, defs, s).contains("fox") or not Snares.words(w, defs, s).contains("otter" if lost == "otter" else "spoiled"):
		return "said as an otter's or spoiled: '%s'" % Snares.words(w, defs, s)
	# taken up: the trap back
	_strip(w, pc.inventory, FISH)
	Work._complete(w, defs, pc, "collect_fish_trap", null)
	if Snares.at(w, Snares.pos_of(s)) != null or Inventory.count(pc.inventory, FISH) != 1:
		return "taken up into the pack"
	return _problems(w)


func a_housemate_sees_to_the_players_fish_trap() -> String:
	if not defs.has("structures", FISH):
		return "no fish trap in the data"
	var w := _world()
	var pc := w.pc_entity()
	var hid := Places.home_id(w, pc)
	var mates: Array = Places.members(w, hid).filter(func(o): return o.id != pc.id)
	if mates.is_empty():
		return "the player should have a housemate"
	for o in mates:
		o.skills["hunting"] = 0.0
	mates[0].skills["hunting"] = 3.0
	var area := Places.area(w, hid)
	var bank := Vector2i(-1, -1)
	var reach := area.grow(Snares.PLAYERS_REACH - 2)
	for y in range(reach.position.y, reach.end.y):
		for x in range(reach.position.x, reach.end.x):
			var p := Vector2i(x, y)
			if not area.has_point(p) and Snares.ground_ok(w, p, FISH) and w.structure_at(p) == null:
				bank = p
				break
		if bank.x >= 0:
			break
	if bank.x < 0:
		return "no water near home to test on"
	var s = Snares._raise(w, defs, bank, pc.id, hid, FISH)
	s["sprung"] = "fish"
	s["snared"] = w.time
	var fish0 := Inventory.count(Places.stock(w, defs, area), "raw_fish")
	Snares._lines(w, defs)
	if Snares.state(s) != "set":
		return "emptied and staked again (%s)" % Snares.state(s)
	if Inventory.count(Places.stock(w, defs, area), "raw_fish") < fish0 + 3:
		return "the fish went into the stores at home"
	var seen := w.events.filter(func(ev): return ev.kind == "snare_seen_to")
	if seen.size() != 1 or int(seen[0].who[0]) != mates[0].id or int(seen[0].who[1]) != pc.id:
		return "one seen-to, by the hunter, for the player"
	if not EventText.sentence(seen[0], w, defs).contains("fish trap"):
		return "said as a fish trap: '%s'" % EventText.sentence(seen[0], w, defs)
	return _problems(w)


func villagers_keep_fish_traps_by_the_water() -> String:
	if not defs.has("structures", FISH):
		return "no fish trap in the data"
	var w := _world()
	var hid := ""
	for pl in w.map.places:   # a village with fish about it
		var id := String(pl.id)
		if Places.members(w, id).filter(func(o): return o.id != w.pc).is_empty():
			continue
		if int(Tools._supply(w, defs, id).get("catch_fish", 0)) > 0 and Places.area(w, id).size.x > 0:
			hid = id
			break
	if hid == "":
		return "no village by the water"
	var people: Array = Places.members(w, hid).filter(func(o): return o.id != w.pc)
	for o in w.living_people():
		o.skills["hunting"] = 0.0
	people[0].skills["hunting"] = 5.0
	var area := Places.area(w, hid)
	var store = Places.stores(w, defs, area)[0]
	for st in Places.stores(w, defs, area):
		_strip(w, st.storage, FISH)
	_give(w, store.storage, "poles", 4)
	_give(w, store.storage, "rope", 2)
	Snares.tally.clear()
	Snares._lines(w, defs)
	var mine = Snares.all(w, FISH).filter(func(s): return String(s.get("owner", "")) == hid)
	if mine.size() != 1 or int(Snares.tally.get("fish_made", 0)) != 1:
		return "one fish trap made from the stores and set (%d, %s)" % [mine.size(), Snares.tally]
	var p = Snares.pos_of(mine[0])
	if not Snares.ground_ok(w, p, FISH) and w.structure_at(p) == null:
		return "set on a bank: %s" % p
	if not area.grow(Snares.LINE_REACH).has_point(p) or area.has_point(p):
		return "about home, outside the village: %s" % p
	w.time += Clock.DAY
	Snares._lines(w, defs)
	if Snares.all(w, FISH).filter(func(s): return String(s.get("owner", "")) == hid).size() > int(Snares.MOST_EACH[FISH]):   # (1.3: as many as pay, to a ceiling)
		return "a fisher keeps at most %d" % int(Snares.MOST_EACH[FISH])
	# out of season, taken up into the store
	w.time += 2 * int(defs.config.calendar.season_days) * Clock.DAY
	Snares._lines(w, defs)
	if not Snares.all(w, FISH).filter(func(s): return String(s.get("owner", "")) == hid).is_empty():
		return "taken up in winter"
	if Inventory.count(Places.stock(w, defs, area), FISH) < 1:
		return "into the store"
	return _problems(w)


# --- nets -----------------------------------------------------------------------------------------

func a_net_brings_more_fish_a_round() -> String:
	if not defs.has("items", "net"):
		return "no net in the data"
	var w := _world()
	var pc := w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "catch_fish")
	for it in ["net", "stone_rod", "iron_rod"]:
		_strip(w, pc.inventory, it)
	if absf(Tools.yield_mult(defs, pc, d) - 1.0) > 1e-6:
		return "by hand, the plain catch"
	_give(w, pc.inventory, "net", 1)
	if Tools.used(defs, pc, d) != "net" or Tools.yield_mult(defs, pc, d) <= 1.0:
		return "a net held brings more a round (%s)" % Tools.yield_mult(defs, pc, d)
	if absf(Tools.mult(defs, pc, d) - 1.0) > 1e-6:
		return "and takes no longer"
	pc.skills["hunting"] = 10.0
	var a := 0
	var b := 0
	for i in 400:
		a += Work.yield_of(w, defs, pc, d, 3.0)
	_strip(w, pc.inventory, "net")
	for i in 400:
		b += Work.yield_of(w, defs, pc, d, 3.0)
	if float(a) < float(b) * 1.35:
		return "more fish over many rounds: %d with against %d without" % [a, b]
	if not Tools.takes_slot(defs, "net"):
		return "a net goes in the tool slot"
	return ""


func the_rods_and_the_net_in_order() -> String:
	if not defs.has("items", "net"):
		return "no net in the data"
	var w := _world()
	var pc := w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "catch_fish")
	for it in ["net", "stone_rod", "iron_rod"]:
		_strip(w, pc.inventory, it)
	_give(w, pc.inventory, "stone_rod", 1)
	_give(w, pc.inventory, "net", 1)
	if Tools.used(defs, pc, d) != "net":
		return "a net over a stone rod: %s" % Tools.used(defs, pc, d)
	_give(w, pc.inventory, "iron_rod", 1)
	if Tools.used(defs, pc, d) != "iron_rod":
		return "an iron rod over a net: %s" % Tools.used(defs, pc, d)
	var fam: Dictionary = Tools.family_of(defs, "net")
	if fam.is_empty() or fam.order != ["iron_rod", "net", "stone_rod"] or String(fam.id) != "iron_rod":
		return "one family, iron rod, net, stone rod: %s" % [fam.get("order", [])]
	if not Tools.family_of(defs, "knife").is_empty():
		return "the knife stays outside every family"
	return ""


func a_fishing_household_knots_a_net() -> String:
	if not defs.has("items", "net"):
		return "no net in the data"
	var w := _world()
	var hid := ""
	for pl in w.map.places:
		var id := String(pl.id)
		if int(Tools._supply(w, defs, id).get("catch_fish", 0)) > 0 and not Places.members(w, id).filter(func(o): return o.id != w.pc).is_empty() and id != Places.home_id(w, w.pc_entity()):
			hid = id
			break
	if hid == "":
		return "no village by the water"
	var people: Array = Places.members(w, hid).filter(func(o): return o.id != w.pc)
	var area := Places.area(w, hid)
	var store = Places.stores(w, defs, area)[0]
	for o in people:
		for it in ["net", "stone_rod", "iron_rod"]:
			_strip(w, o.inventory, it)
		o.skills["fishing"] = 0.0
	for st in Places.stores(w, defs, area):
		for it in ["net", "stone_rod", "iron_rod", "rope", "iron"]:
			_strip(w, st.storage, it)
	people[0].skills["fishing"] = 8.0
	_give(w, store.storage, "thatch", 6)
	var fishing := func(): return Tools.wants(w, defs, hid, people).filter(func(x): return x.fam.order.has("net"))   # (the household's other tools, an axe, a hoe, come first or not: the rods' family alone here)
	var ws: Array = fishing.call()
	if ws.size() != 1 or String(ws[0].kind) != "missing":
		return "a fishing household with no fishing gear wants one: %s" % [ws]
	var pid = Tools.job(w, defs, people[0], area, store, "need", people, ws)
	if pid != "knot_reed_net":
		return "...and knots a net from reeds: '%s'" % pid
	_give(w, store.storage, "stone_rod", 1)
	ws = fishing.call()
	if ws.size() != 1 or String(ws[0].kind) != "better":
		return "with a stone rod, a better one is still wanted: %s" % [ws]
	pid = Tools.job(w, defs, people[0], area, store, "better", people, ws)
	if pid != "knot_reed_net":
		return "...a net, knotted: '%s'" % pid
	var want := {}
	for x in ws:
		want = {"u": x.u, "tool": Tools._hand_better(w, defs, hid, people, x), "kind": "better"}
	if String(want.tool) != "net":
		return "the want names the net: %s" % [want]
	if not Tools.want_words(defs, want).begins_with("A fishing net to make"):
		return "the chore board's words: '%s'" % Tools.want_words(defs, want)
	_give(w, store.storage, "net", 1)
	ws = fishing.call()
	if not ws.is_empty() and Tools.job(w, defs, people[0], area, store, "better", people, ws) == "knot_reed_net":
		return "with a net at home, no more"
	return ""


func the_pictures_and_the_words() -> String:
	var art = load("res://view/tile_art.gd")
	if not art.get_script_method_list().any(func(m): return String(m.name) == "fish_trap_image"):
		return "no fish trap picture"
	var seen := {}
	for st in ["set", "fish", "otter", "spoiled", "broke"]:
		var img: Image = art.fish_trap_image(st)
		if img == null or img.get_width() != TileArt.TILE or img.is_invisible():
			return "a fish trap drawn %s" % st
		seen[img.get_data()] = true
	if seen.size() < 3:
		return "set, holding fish, and broken look different (%d)" % seen.size()
	for it in ["net", "fish_trap"]:
		if not ResourceLoader.exists("res://art/icons/FH_%s.png" % it) or String(defs.get_def("items", it).get("icon", "")) != "FH_" + it:
			return "the %s has its own icon" % it
	var page := Help.text("gathering", defs)
	for w in ["Fish traps", "Tracks", "more with a fishing net"]:
		if not page.contains(w):
			return "Help's gathering page tells of '%s'" % w
	var t := {"x": 10, "y": 10, "tx": 10, "ty": 30, "until": 1, "k": "", "fresh": 0}
	if Tracks == null or Tracks.words(defs, t) != "Old tracks, heading south. You can't tell what made them.":
		return "unnamed old tracks: '%s'" % (Tracks.words(defs, t) if Tracks != null else "")
	if EventText.snare_catch_words(defs, {}, "otter", FISH) != "an otter had had the catch" or not EventText.snare_catch_words(defs, {}, "broke", FISH).contains("fish"):
		return "a fish trap's catch words"
	return ""


func a_fishing_trip_packs_the_net() -> String:
	if not defs.has("items", "net"):
		return "no net in the data"
	var w := _world()
	var pc := w.pc_entity()
	var hid := Places.home_id(w, pc)
	var mates: Array = Places.members(w, hid).filter(func(o): return o.id != pc.id)
	if mates.is_empty():
		return "no housemate"
	var e = mates[0]
	var area := Places.area(w, hid)
	for it in ["net", "stone_rod", "iron_rod"]:
		_strip(w, e.inventory, it)
		for st in Places.stores(w, defs, area):
			_strip(w, st.storage, it)
	var store = Places.stores(w, defs, area)[0]
	_give(w, store.storage, "stone_rod", 1)
	_give(w, store.storage, "net", 1)
	var got := {}
	TripKit._tools(w, defs, e, area, ["catch_fish"], got)
	if Inventory.count(e.inventory, "net") != 1 or Inventory.count(e.inventory, "stone_rod") != 0:
		return "the net packed, not the stone rod: %s" % got
	return ""
