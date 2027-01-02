extends SceneTree
## 1.6 the land (systems/imprint.gd; the designer, 2026-12-28 to 2026-12-30: "Oaksinging makes the forest take
## over empty tiles faster. Digging out the earth makes the grass grow back slower over paths", "yep, let sung
## woods grow between the huts", "game keeps away from a working smelter and from wrecked ground", "add wearing
## to stone paths similar how grass wears down to dirt paths"): what people do marks the land. Sung woods come
## faster and between the huts, clear of all that is built and walked; dug and smoked-over ground stays brown;
## soot rises and washes off; game and fish keep away, in every tier's yields and walking about; turf by a full
## pen keeps the woods out; the hauled road widens; and stone paths wear smooth.
## tests/test_land160.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_land160.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const Imprint := preload("res://sim/systems/imprint.gd")
const Wilding := preload("res://sim/systems/wilding.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Places := preload("res://sim/systems/places.gd")
const Land := preload("res://sim/systems/land.gd")
const Wildlife := preload("res://sim/systems/wildlife.gd")
const Snares := preload("res://sim/systems/snares.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Pens := preload("res://sim/systems/pens.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Ways := preload("res://sim/systems/ways.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-30T00:00:00Z"
const V := "brackenford"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["sung_woods_come_faster", "sung_woods_between_the_huts", "turf_keeps_the_woods_out", "dug_ground_stays_brown",
			"soot_rises_and_washes_off", "game_shuns_scars", "game_shuns_a_working_smelter", "game_turns_back", "muck_drives_the_fish_off",
			"hauling_widens_a_trail", "far_rounds_wear_the_road", "raiders_take_the_road", "stone_wears_smooth", "stone_wears_out_of_sight", "the_richest_ground_yields",
			"the_same_after_a_reload"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## 1.7.2 (found by the hundred-year test): ground worth more than four times the ordinary gave nothing at all
## in the day step, and a script error with it. It gives the most of any.
func the_richest_ground_yields() -> String:
	for rich: float in [1.0, 3.9, 4.0, 4.1, 7.5]:
		var w := _world()
		var pid := "forage"
		for id in defs.ids("processes"):
			if Land.wild(defs, String(id)) and String(Land.spec(defs, String(id))[0]) == "forest":
				pid = String(id)
				break
		var z: Array = []
		for place in w.map.places:
			if String(place.id) == V:
				z = Land.reach_zone(w, defs, place, "forest")
		if z.is_empty():
			return "no woods in reach to try it on"
		var per := {}
		for q in z:
			per[int(q[0])] = rich
		Land._memo_now(w, preload("res://sim/systems/years.gd").land_mult(w, defs))[pid] = per
		var got := Land.abstract_yield(w, defs, V, pid)
		var best := 0.0
		for q in z:
			best = maxf(best, rich * float(q[3]))
		if got <= 0.0 or got > best + 0.001 or got < best * 0.5:
			return "%s on ground worth %.1f yields %.3f, the best square %.3f" % [pid, rich, got, best]
	return ""


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 4)]


func _ground(w: World, p: Vector2i, to: String) -> void:
	Wilding._change(w, defs, [[p, to]])   # (kept with the save, as all worked ground is)


## Open grass, `r` all over (nothing standing in it).
func _field(w: World, r: Rect2i, to := "grass") -> void:
	var changes := []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			changes.append([Vector2i(x, y), to])
			w.paths.erase(y * w.map.width + x)
			w.footfall.erase(y * w.map.width + x)
	Wilding._change(w, defs, changes)


## A wide stretch far from every place and building, on the map: its corner.
func _wilds(w: World, size: int) -> Rect2i:
	for y in range(8, w.map.height - size - 8, 8):
		for x in range(8, w.map.width - size - 8, 8):
			var r := Rect2i(x, y, size, size)
			if w.map.places.any(func(pl): return (pl.area as Rect2i).grow(30).intersects(r)):
				continue
			if w.structures.any(func(s): return r.grow(4).has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))):
				continue
			return r
	return Rect2i()


func _dig(w: World, at: Vector2i, n: int) -> void:
	for k in n:
		var p := at + Vector2i(k % 3, k / 3)
		_ground(w, p, "grass")
		Work.work_out(w, defs, p, "spoil")


func _days(w: World, n: int, what: Callable) -> void:
	for d in n:
		w.time += Clock.DAY
		what.call()


func _woods_in(w: World, r: Rect2i) -> Dictionary:
	var out := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if w.map.in_bounds(Vector2i(x, y)) and w.map.has_tag(Vector2i(x, y), "forest"):
				out[Vector2i(x, y)] = true
	return out


## `n` songs sung by someone of `place`, by the one way every song's price is paid.
func _sing(w: World, place: String, n: int) -> void:
	var e = Places.members(w, place).filter(func(m): return m.pos != null)[0]
	var d: Dictionary = {}
	for pid in defs.ids("processes"):
		if defs.get_def("processes", pid).has("sung"):
			d = defs.get_def("processes", pid)
			break
	for i in n:
		e.needs["rest"] = 100.0
		Oaksong.paid(w, defs, e, d)


func _smelter(w: World, at: Vector2i) -> Dictionary:
	var fp: Array = defs.get_def("structures", "smelter").footprint
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			_ground(w, at + Vector2i(dx, dy), "grass")
	var s: Dictionary = w.add_structure(defs, "smelter", at, 0.0, false)
	w.index_structures(defs)
	return s


func _hunt(w: World, p: Vector2i) -> float:
	return Land.mult_at(w, defs, "hunt_small_game", p)


# --- singing ------------------------------------------------------------------------------------

func _grown(songs: int) -> Array:
	var w := _world()
	var r: Rect2i = Places.area(w, V).grow(Imprint.SUNG_ROUND)
	var was := _woods_in(w, r)
	for y in 3:
		_sing(w, V, songs)
		_days(w, 30, func(): Wilding.day(w, defs))
	var now := _woods_in(w, r)
	return [w, now.keys().filter(func(p): return not was.has(p)), was]


func sung_woods_come_faster() -> String:
	var quiet: Array = _grown(0)
	var sung: Array = _grown(5)
	var few: Array = _grown(1)
	print("   woods come up about %s in 90 days: %d with no songs, %d with one a month, %d with five" % [V, quiet[1].size(), few[1].size(), sung[1].size()])
	if sung[1].size() < 25 or sung[1].size() < 4 * maxi(1, quiet[1].size()):
		return "a sung land's woods come no faster"
	if few[1].size() >= sung[1].size() or few[1].size() <= quiet[1].size():
		return "the more sung, the more woods: %d, %d, %d" % [quiet[1].size(), few[1].size(), sung[1].size()]
	return _problems(sung[0])


## Swallowed: sung over for years, a wood through the village; every way still open, nothing stood on. (A made
## land's village: its huts stand in grass, with woods by them.)
func sung_woods_between_the_huts() -> String:
	var w := World.new()
	w.found(defs, 5, UTC, true, {"map": "made"})
	w._defs = defs
	var pid := "elderbourne"
	var area: Rect2i = Places.area(w, pid)
	var was := _woods_in(w, area)
	var before: Array = Paths.network(w, defs, pid).duplicate()
	for y in 12:
		_sing(w, pid, 6)
		_days(w, 30, func(): Wilding.day(w, defs))
	var new := _woods_in(w, area).keys().filter(func(p): return not was.has(p))
	print("   %d tiles of woods come up inside %s in six years of song (it had %d)" % [new.size(), pid, was.size()])
	if new.size() < 40:
		return "no woods between the huts"
	var net := {}
	for p in before:
		net[p] = true
	for p: Vector2i in new:
		if net.has(p) or w.paths.has(p.y * w.map.width + p.x):
			return "woods on a way at %s" % p
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if w.structure_at(p + Vector2i(dx, dy)) != null:
					return "woods against a building at %s" % p
	var hub: Vector2i = Paths._hub(w, area, area)
	for m in Places.members(w, pid):
		if m.pos != null and area.has_point(m.pos) and m.pos != hub and Pathing.find(w.map, m.pos, hub).is_empty():
			return "%s is shut in at %s" % [m.name, m.pos]
	return _problems(w)


# --- herding ------------------------------------------------------------------------------------

func turf_keeps_the_woods_out() -> String:
	var got := []
	for beasts in [0, 12]:
		var w := _world()
		var pen = null
		for s in w.structures:
			if Livestock.is_pen(defs, s) and Places.area(w, V).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
				pen = s
		if pen == null:
			return "%s has no pen" % V
		for a in Livestock.owned(w, V):
			Animals.remove(w, a)
		var box: Rect2i = Livestock._rect(defs, pen)
		for i in beasts:
			Livestock.keep(w, defs, "goat", V, Livestock.pen_tile(w, defs, pen, box.get_center()), 2)
		Pens.forget(w, V)
		var ring := box.grow(3)
		for y in range(ring.position.y, ring.end.y):
			for x in range(ring.position.x, ring.end.x):
				var p := Vector2i(x, y)
				if w.structure_at(p) == null and w.map.terrain_at(p) in ["grass", "meadow", "village_ground"]:
					_ground(w, p, "grass")
					w.paths.erase(y * w.map.width + x)
					if maxi(absi(x - box.get_center().x), absi(y - box.get_center().y)) % 2 == 0:
						_ground(w, p, "forest")
		var was := _woods_in(w, ring)
		for y in 4:
			_sing(w, V, 6)
			_days(w, 30, func(): Wilding.day(w, defs))
		var t: Array = Imprint.turf(w, defs).filter(func(q): return (q[0] as Rect2i).intersects(box))
		got.append([_woods_in(w, ring).size() - was.size(), t[0] if not t.is_empty() else null, w.structures.filter(func(s): return s == pen).size()])
	print("   woods come up round the pen: %d with no beasts, %d with twelve goats; the turf %s" % [got[0][0], got[1][0], got[1][1]])
	if got[0][1] != null or got[1][1] == null:
		return "turf where there are beasts, and only there: %s" % [got]
	if got[0][0] <= 0:
		return "no woods came up round an empty pen: nothing tested"
	if got[1][0] != 0:
		return "woods came up in the turf"
	if float(got[1][1][2]) <= 0.0:
		return "twelve goats in one pen leave no bare ground"
	return ""


# --- digging and smelting -------------------------------------------------------------------------

func dug_ground_stays_brown() -> String:
	var got := []
	for dug in [0, 9]:
		var w := _world()
		var r := _wilds(w, 24)
		_field(w, r)
		var c := r.get_center()
		if dug > 0:
			_dig(w, c, dug)
		var p := c + Vector2i(-2, 0)
		for k in 60:
			Paths.footstep(w, defs, p)
		Paths.settle(w, defs)
		if String(w.paths.get(Paths.index(w, p), "")) != "worn_path":
			return "the ground wasn't trodden bare"
		var days := 0
		while w.paths.has(Paths.index(w, p)) and days < 400:
			w.time += Clock.DAY
			Paths.day(w, defs)
			days += 1
		got.append(days)
	print("   a trodden tile is grass again in %d days, by a pit in %d" % got)
	return "" if got[1] >= got[0] * 2 else "grass comes back as fast by a pit"


func soot_rises_and_washes_off() -> String:
	var w := _world()
	var r := _wilds(w, 24)
	_field(w, r)
	var s := _smelter(w, r.get_center())
	for d in 8:
		s.fuel = 50.0
		w.time += Clock.DAY
		Fire.warm(w, defs, s, Clock.DAY)
		Imprint.day(w, defs)
	var hot := int(s.get("soot", [0])[0])
	s.fuel = 0.0
	var back := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if back.world == null:
		return "the save doesn't load: %s" % [back.error]
	var kept = back.world.structures.filter(func(q): return int(q.id) == int(s.id))[0].get("soot")
	if kept == null or kept != s.soot:
		return "soot isn't kept: %s for %s" % [kept, s.soot]
	_days(w, 30, func(): Imprint.day(w, defs))
	var after := int(s.get("soot", [0])[0])
	_days(w, 200, func(): Imprint.day(w, defs))
	print("   soot %d after eight days' burning, %d thirty days cold, gone: %s" % [hot, after, not s.has("soot")])
	return "" if hot >= 900 and after < hot / 2 and not s.has("soot") else "soot %d, %d, %s" % [hot, after, s.get("soot")]


## The yield (every tier's: Land's), a snare's chances, and the packs that come, all poorer by a pit.
func game_shuns_scars() -> String:
	var w := _world()
	var r := _wilds(w, 48)
	_field(w, r, "forest")
	var c := r.get_center()
	var far := r.position + Vector2i(1, 1)
	var was := [_hunt(w, c), _hunt(w, far), Snares.game_at(w, defs, c + Vector2i(-1, 0))]
	_dig(w, c, 9)
	var now := [_hunt(w, c), _hunt(w, far), Snares.game_at(w, defs, c + Vector2i(-1, 0))]
	print("   small game by the pit %.2f, was %.2f; 23 tiles off %.2f, was %.2f; a snare's chances %.2f, was %.2f" % [now[0], was[0], now[1], was[1], now[2], was[2]])
	if was[0] <= 0.0 or now[0] > was[0] * 0.4 or now[2] > was[2] * 0.4:
		return "the hunting is no poorer by the pit"
	if now[1] < was[1] * 0.8:
		return "the pit is felt too far off"
	var came := 0
	for k in 40:
		came += Wildlife.thin(w, defs, "deer", c + Vector2i(-1, 0), 3)
	if came > 60:
		return "deer come to a pit as anywhere: %d of 120" % came
	w.entities[w.homestead].ai.erase("spoil")
	Imprint.day(w, defs)
	return "" if is_equal_approx(_hunt(w, c + Vector2i(-6, 0)), was[0]) or _hunt(w, c + Vector2i(-6, 0)) > now[0] * 2.0 else "the game never comes back"


func game_shuns_a_working_smelter() -> String:
	var w := _world()
	var r := _wilds(w, 48)
	_field(w, r, "forest")
	var c := r.get_center()
	var s := _smelter(w, c)
	Imprint.day(w, defs)
	var cold := _hunt(w, c + Vector2i(-4, 0))
	for d in 6:
		s.fuel = 50.0
		w.time += Clock.DAY
		Fire.warm(w, defs, s, Clock.DAY)
		Imprint.day(w, defs)
	var hot := _hunt(w, c + Vector2i(-4, 0))
	print("   small game by a smelter: %.2f cold, %.2f working" % [cold, hot])
	return "" if cold > 0.0 and hot < cold * 0.4 else "the game doesn't mind the smoke"


## A deer walking about never goes nearer a pit than it is.
func game_turns_back() -> String:
	var got := []
	for dug in [0, 9]:
		var w := _world()
		var r := _wilds(w, 64)
		_field(w, r)
		var c := r.get_center()
		if dug > 0:
			_dig(w, c, dug)
		var near := 0
		for k in 12:
			var at := c + Vector2i(-26, k * 2 - 12)
			var e = Animals.spawn_at(w, defs, "deer", at)
			for step in 700:
				Animals._wander(w, e, 1)
				if Vector2(e.pos - c).length() < 16.0:
					near += 1
		got.append(near)
	print("   twelve deer, 700 steps each: %d steps within 16 tiles of the middle, %d with a pit there" % got)
	return "" if got[0] > 100 and got[1] * 5 < got[0] else "deer walk up to the pit"


func muck_drives_the_fish_off() -> String:
	var w := _world()
	var r := _wilds(w, 48)
	_field(w, r)
	var c := r.get_center()
	for y in range(r.position.y, r.end.y):
		_ground(w, Vector2i(c.x, y), "stream")
	var bank := c + Vector2i(1, 0)
	var was := Land.mult_at(w, defs, "catch_fish", bank)
	var s := _smelter(w, c + Vector2i(4, 0))
	s["soot"] = [1000, 0]
	Imprint.day(w, defs)
	var smoke := Land.mult_at(w, defs, "catch_fish", bank)
	_dig(w, c + Vector2i(2, 6), 9)
	var now := Land.mult_at(w, defs, "catch_fish", bank)
	var up := Land.mult_at(w, defs, "catch_fish", Vector2i(c.x + 1, r.position.y + 1))
	print("   fish: %.2f, by a smelter alone %.2f, by a pit %.2f, up the stream %.2f" % [was, smoke, now, up])
	if was <= 0.0 or not is_equal_approx(was, smoke):
		return "smoke isn't muck"
	if now > was * 0.6:
		return "as many fish by the pit"
	if up < was * 0.95:
		return "the muck runs too far"
	return "" if "fish" in Imprint.words(w, defs, Vector2i(c.x, c.y)) else "the inspector doesn't say so: %s" % Imprint.words(w, defs, Vector2i(c.x, c.y))


# --- trade --------------------------------------------------------------------------------------

## The tiles across a way at `x` trodden bare.
func _wide(w: World, r: Rect2i, x: int) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		n += int(w.paths.has(y * w.map.width + x))
	return n


## One loaded journey there and back, out of sight, an hour at a time as Rounds walks it.
func _haul(w: World, a: Vector2i, b: Vector2i, by: int) -> void:
	for leg in [[a, b], [b, a]]:
		var at: Vector2i = leg[0]
		for h in 6:
			Imprint.laden = by
			at = Tiers.toward(w, defs, at, leg[1], 30)


func hauling_widens_a_trail() -> String:
	var w := _world()
	var r := _wilds(w, 40)
	_field(w, r)
	var a := Vector2i(r.position.x + 1, r.get_center().y)
	var b := Vector2i(r.end.x - 2, a.y)
	var e = Places.members(w, V)[0]
	e.inventory = [{"item": "poles", "qty": 1, "spoil": 0.0}]
	var light := Imprint.feet(w, defs, e)
	e.inventory = [{"item": "handcart", "qty": 1, "spoil": 0.0}, {"item": "stone", "qty": 12, "spoil": 0.0}]
	var by := Imprint.feet(w, defs, e)
	if light != 1 or by < 5 or by > 40:
		return "a load's feet: %d with a pole, %d with a cart of stone" % [light, by]
	var seen := []
	for k in 60:   # somebody with nothing to carry, every day
		w.time += Clock.DAY
		_haul(w, a, b, 1)
		Paths.day(w, defs)
	seen.append(_wide(w, r, a.x + 18))
	for every in [12, 1]:
		for k in 60:
			w.time += Clock.DAY
			if k % every == 0:
				_haul(w, a, b, by)
			Paths.day(w, defs)
		seen.append(_wide(w, r, a.x + 18))
	print("   a cart of stone treads as %d; tiles across the way: walkers alone %d, a cart every twelve days %d, one a day %d" % ([by] + seen))
	if seen[0] > 1 or seen[1] < 1 or seen[2] < 3:
		return "the way doesn't widen by what's hauled: %s" % [seen]
	_days(w, 200, func(): Paths.day(w, defs))
	return "" if _wide(w, r, a.x + 18) == 0 else "the road stays with nobody on it"


func _pair(w: World) -> Array:
	var ids: Array = w.map.places.map(func(p): return String(p.id)).filter(func(p): return not Places.members(w, p).is_empty())
	var best := []
	for a in ids:
		for b in ids:
			if a < b:
				var route: Array = Ways.foot_route(w.map, Ways._spot(w, defs, a), Ways._spot(w, defs, b))
				if route.size() > 20 and (best.is_empty() or route.size() < best[2].size()):
					best = [a, b, route]
	return best


## A round settled at once (a skip, or far away) wears the same road: booked by Rounds, trodden by Ways.
func far_rounds_wear_the_road() -> String:
	var w := _world()
	var pr := _pair(w)
	var e = Places.members(w, pr[0]).filter(func(m): return m.id != w.pc)[0]
	w.skipping = true
	e.tier = 3
	var tot := 0
	for k in 6:
		if Places.put_at(w, defs, e, Places.area(w, pr[0]), "poles", 4):
			w.ledger_change("poles", 4)
		if not Rounds._set_out(w, defs, e, pr[0], pr[1], "asked", {"poles": 4}):
			return "the round never set out"
		Rounds._finish(w, defs, e)
	var pe = w.entities[int(w.place_ids[pr[0]])]
	if int(pe.ai.get("road_feet", {}).get(pr[1], 0)) < 6:
		return "the journeys aren't booked: %s" % [pe.ai.get("road_feet")]
	w.entities[w.homestead].ai["trips"] = [999999]   # (a party out: its group, kept on the homestead; the roads leave it be)
	Ways.day_step(w, defs)
	if not w.entities[w.homestead].ai.trips is Array:
		return "the parties' groups were taken for journeys"
	Paths.settle(w, defs)
	for p in pr[2]:
		tot += int(w.footfall.get(Paths.index(w, p), 0) > 0)
	print("   %s to %s: %d tiles, %d of them trodden" % [pr[0], pr[1], pr[2].size(), tot])
	if pe.ai.has("road_feet"):
		return "still booked"
	return "" if tot * 3 > pr[2].size() else "no road worn"


## A raider going from one village's hut to the other's store, step for step as Raids walks them: the
## steps of it on trodden ground, with no loads hauled between the two and after sixty days of them.
func raiders_take_the_road() -> String:
	var w := _world()
	var pr := _pair(w)
	var seen := []
	var steps := 0
	for go in 2:
		var at := Vector2i(Places.members(w, pr[0])[0].pos)
		var st: Dictionary = Raids.store_in(w, Places.area(w, pr[1]))
		var to: Vector2i = Places.beside(w, defs, st, at)
		var on := 0
		steps = 0
		while at != to and steps < 600:
			at = Raids._toward(w, at, to, 1, null)
			on += int(w.paths.get(Paths.index(w, at), "") == "worn_path")
			steps += 1
		seen.append(on)
		if go == 0:
			for k in 60:
				w.time += Clock.DAY
				Imprint.tread(w, defs, pr[2][0], pr[2], pr[2].size(), 9)
				Paths.day(w, defs)
	print("   %s to %s: %d of a raider's %d steps are on the hauled road (%d before there was one)" % [pr[0], pr[1], seen[1], steps, seen[0]])
	return "" if seen[1] > seen[0] + steps / 4 else "the raider doesn't walk the road: %s" % [seen]


# --- stone ---------------------------------------------------------------------------------------

func stone_wears_smooth() -> String:
	var w := _world()
	var r := _wilds(w, 24)
	_field(w, r)
	var p := r.get_center()
	for x in 4:
		Paths.set_kind(w, defs, p + Vector2i(x, 0), "stone_path")
	var i := Paths.index(w, p)
	var seen := [Paths.worn_smooth(w, defs, i)]
	for n in [160, 400, 1000]:
		for k in n:
			Paths.footstep(w, defs, p)
		if Paths.worn_smooth(w, defs, i) != seen[-1]:
			return "worn by the day's steps before the night"
		Paths.settle(w, defs)
		seen.append(Paths.worn_smooth(w, defs, i))
	if seen != [0, 1, 2, 3]:
		return "the looks of wear: %s" % [seen]
	if String(w.paths[i]) != "stone_path" or Paths.worn_smooth(w, defs, i + 1) != 0:
		return "one kind of stone path, worn only where walked"
	var rev: int = w.paths_rev
	_days(w, 160, func(): Paths.day(w, defs))
	if Paths.worn_smooth(w, defs, i) >= 3 or w.paths_rev == rev or String(w.paths[i]) != "stone_path":
		return "left alone it roughens again, and is stone still"
	Paths.set_kind(w, defs, p, "")
	_days(w, 60, func(): Paths.day(w, defs))
	return "" if not w.paths.has(i) else "bare for ever where the stone was taken up"


## A village out of sight walks its own stone: worn most by its middle, and the same after a reload.
func stone_wears_out_of_sight() -> String:
	var w := _world()
	var net := Paths.network(w, defs, V)
	if net.size() < 10:
		return "%s has no ways to pave" % V
	for p in net:
		Paths.set_kind(w, defs, p, "stone_path")
	w.skipping = true
	_days(w, 240, func(): Paths.day(w, defs))
	net = Paths.network(w, defs, V)
	var near := Paths.worn_smooth(w, defs, Paths.index(w, net[0]))
	var far := Paths.worn_smooth(w, defs, Paths.index(w, net[-1]))
	print("   %d living there: worn %d by the middle, %d at the far end" % [Places.members(w, V).size(), near, far])
	if near <= far or near < 2:
		return "worn %d by the middle and %d at the end" % [near, far]
	var back := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	return "" if back.world != null and Paths.worn_smooth(back.world, defs, Paths.index(w, net[0])) == near else "lost on a reload"


## The land's own part of the save, played on from a reload: the ground, the ways, the footfall, and the marks.
func the_same_after_a_reload() -> String:
	var w := _world()
	_sing(w, V, 6)
	var at := _wilds(w, 24)
	_field(w, at)
	_dig(w, at.get_center(), 5)
	var s := _smelter(w, at.position + Vector2i(3, 3))
	s["soot"] = [600, 5000]
	for p in Paths.network(w, defs, V).slice(0, 12):
		Paths.set_kind(w, defs, p, "stone_path")
	w.skipping = true
	for t in 5:
		_turns(w)
	var b := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if b.world == null:
		return "%s" % [b.error]
	var w2 = b.world
	w2._defs = defs
	w2.skipping = true
	for t in 5:
		_turns(w)
		_turns(w2)
		if w.map.cells != w2.map.cells:
			var odd := []
			for i in w.map.cells.size():
				if w.map.cells[i] != w2.map.cells[i]:
					odd.append([i % w.map.width, i / w.map.width, w.map.terrain_ids[w.map.cells[i]], w2.map.terrain_ids[w2.map.cells[i]]])
			return "the ground differs by day %d: %s" % [4 * t + 4, odd.slice(0, 6)]
	if w.paths != w2.paths or w.footfall != w2.footfall:
		return "the ways differ: %d and %d trodden" % [w.footfall.size(), w2.footfall.size()]
	for p in w.map.places:
		if w.entities[int(w.place_ids[p.id])].ai.get("sung") != w2.entities[int(w2.place_ids[p.id])].ai.get("sung"):
			return "the songs differ"
	var soot := func(o): return o.structures.filter(func(q): return q.has("soot")).map(func(q): return q.soot)
	return "" if soot.call(w) == soot.call(w2) and Imprint.scars(w, defs) == Imprint.scars(w2, defs) else "the soot differs"


func _turns(w) -> void:
	for d in 4:
		w.time += Clock.DAY
		Wilding.day(w, defs)
		Paths.day(w, defs)
