extends SceneTree
## 1.5: pasture in pens (sim/systems/pens.gd): whole numbers, a pen of plain grass 16, with the same
## balance as before them; better ground gives more, and no ground gives less; over it the animals share
## the grass, eat from the stores, and have no young; a household leans to better ground for a new pen;
## a mark for each joined pen, in its middle, with what is used and given.
## tests/test_pasture150.py runs it.
##   godot --headless --path game --script res://tools/check_pasture150.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Pens := preload("res://sim/systems/pens.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Help := preload("res://view/help.gd")

const PEN_AT := Vector2i(52, 133)   # plain grass by the homestead

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["each_kind_takes_a_whole_number", "a_pen_holds_two_cows", "over_its_pasture_they_share_eat_hay_and_have_no_young",
			"better_ground_gives_more_and_none_gives_less", "the_ground_is_read_again_only_when_it_changes", "a_crowded_pen_on_grass_is_not_one_on_fescue",
			"a_new_pen_leans_to_better_ground", "a_nest_goes_beside_the_hens_own_pen", "a_joined_pen_has_one_mark_in_its_middle", "looking_at_a_pen_changes_nothing", "the_words_say_pasture"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _season(w: World, index: int, day_in := 4, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _run(w: World, seconds: int, step := Clock.HOUR) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		Sim.run(w, defs, mini(step, seconds))
		seconds -= step


func _ground(w: World, r: Rect2i, terrain: String) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			w.map.set_terrain(Vector2i(x, y), terrain)


func _keep(w: World, kind: String, n: int, at := PEN_AT) -> Array:
	var out := []
	for i in n:
		out.append(Livestock.keep(w, defs, kind, "homestead", at + Vector2i(i % 3, (i / 3) % 3)))
	return out


func each_kind_takes_a_whole_number() -> String:
	var want := {"hen": 1, "goat": 4, "sheep": 4, "pig": 4, "cow": 8, "cat": 0}
	for k in want:
		if Pens.room_of(defs, k) != int(want[k]):
			return "a %s takes %d, not %d" % [k, Pens.room_of(defs, k), want[k]]
	for k in defs.ids("animals"):
		if defs.get_def("animals", k).has("livestock") and not want.has(k):
			return "a kind this check doesn't know: %s" % k
	var w := _world()
	var pen := w.add_structure(defs, "pen", PEN_AT)
	_keep(w, "goat", 1)
	_keep(w, "hen", 2)
	_keep(w, "cow", 1)
	_keep(w, "cat", 1)
	var r := Pens.reading(w, defs, pen)
	return "" if int(r.used) == 14 and int(r.given) == 16 else "a goat, 2 hens, a cow, and a cat take 14 of 16: %s" % [r]


## What a pen of plain grass holds of each kind (the designer, 2026-12-30: "let's make each pen 16 so it fits
## two cows"; 24 when 1.5 first went on the phone).
func a_pen_holds_two_cows() -> String:
	var was := {"hen": 16, "goat": 4, "sheep": 4, "pig": 4, "cow": 2}
	for k in was:
		if Pens.pen_room(defs, {"type": "pen"}) != int(was[k]) * Pens.room_of(defs, k):
			return "a pen of plain grass feeds %d %s" % [was[k], k]
		var w := _world()
		var pen := w.add_structure(defs, "pen", PEN_AT)
		_keep(w, k, int(was[k]))
		var r := Pens.reading(w, defs, pen)
		if Pens.over(r) or int(r.used) != int(r.given):
			return "%d %s just fill it: %s" % [was[k], k, r]
		Pens.crowd(w, defs, "homestead")
		if Livestock.owned(w, "homestead").any(func(a): return a.ai.has("crowd")):
			return "and all of them graze their fill"
	return ""


func over_its_pasture_they_share_eat_hay_and_have_no_young() -> String:
	var w := _world()
	_season(w, 0, 2, 9)   # spring: grazing, and goats breed
	w.add_structure(defs, "pen", PEN_AT)
	var goats := _keep(w, "goat", 8)
	Pens.crowd(w, defs, "homestead")
	if goats.any(func(a): return int(a.ai.get("crowd", 1000)) != 500):
		return "eight goats (32) on 16 find half their grass: %s" % [goats[0].ai]
	if Pens.breed_room(w, defs, "homestead", "goat") > 0.0 or Pens.room_left(w, defs, "homestead", "goat") != 0:
		return "no pasture for a kid"
	var store = Places.store(w, defs, w.pc_entity(), Places.area(w, "homestead"))
	store.storage.append({"item": "hay", "qty": 60, "spoil": 0.0})
	w.ledger_change("hay", 60)
	var before := _hay(w)
	_run(w, 5 * Clock.DAY)
	var born := w.events.filter(func(ev): return ev.kind == "born_animal" and String(ev.data.get("place", "")) == "homestead").size()
	if born > 0:
		return "born in a full pen: %d" % born
	if _hay(w) >= before:
		return "they eat hay for the rest, even in spring (%d, then %d)" % [before, _hay(w)]
	if goats.any(func(a): return not a.alive):
		return "with hay in the store none starves"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func _hay(w: World) -> int:
	var n := 0
	for s in w.structures:
		for st in s.get("storage", []):
			if st.item == "hay":
				n += int(st.qty)
	return n


func better_ground_gives_more_and_none_gives_less() -> String:
	for t in defs.ids("terrain"):
		if Pens.ground_gives(defs, t) < 100:
			return "%s gives less than plain grass" % t
	var w := _world()
	var pen := w.add_structure(defs, "pen", PEN_AT)
	var r := Rect2i(PEN_AT, Vector2i(3, 3))
	var want := {"grass": 16, "village_ground": 16, "path": 16, "forest_floor": 16, "fescue_sown": 16, "meadow": 20, "fescue": 24}
	for t in want:
		_ground(w, r, t)
		if Pens.pasture_of(w, defs, pen) != int(want[t]):
			return "on %s it gives %d, not %d" % [t, Pens.pasture_of(w, defs, pen), want[t]]
	_ground(w, r, "grass")
	var last := 16
	for i in 9:   # a tile of fescue at a time: never a step down, and whole
		w.map.set_terrain(PEN_AT + Vector2i(i % 3, i / 3), "fescue")
		var now := Pens.pasture_of(w, defs, pen)
		if now < last:
			return "%d tiles sown give %d, less than %d" % [i + 1, now, last]
		last = now
	var beside := w.add_structure(defs, "pen", PEN_AT + Vector2i(3, 0))
	var g := Pens.reading(w, defs, beside)
	if int(g.given) != 40 or int(g.plain) != 32:
		return "with a pen of grass beside it, 24 and 16: %s" % [g]
	# No pen standing in the map's own villages gives less than it did.
	for s in Livestock.pens(w, defs):
		if Pens.pasture_of(w, defs, s) < Pens.pen_room(defs, s):
			return "the pen at %s gives less than it did" % [s.pos]
	return ""


func the_ground_is_read_again_only_when_it_changes() -> String:
	var w := _world()
	var pen := w.add_structure(defs, "pen", PEN_AT)
	Pens.pasture_of(w, defs, pen)
	w._pen_given[int(pen.id)] = 99   # (what is kept is what is given)
	if Pens.pasture_of(w, defs, pen) != 99:
		return "kept while the ground stands as it is"
	w.map.set_terrain(PEN_AT, "meadow")
	return "" if Pens.pasture_of(w, defs, pen) == 16 else "worked out afresh when a tile changes: %d" % Pens.pasture_of(w, defs, pen)


func a_crowded_pen_on_grass_is_not_one_on_fescue() -> String:
	var w := _world()
	w.add_structure(defs, "pen", PEN_AT)
	var goats := _keep(w, "goat", 5)
	_ground(w, Rect2i(PEN_AT, Vector2i(3, 3)), "fescue")
	Pens.crowd(w, defs, "homestead")
	if goats.any(func(a): return a.ai.has("crowd")):
		return "five goats (20) on fescue (24) graze their fill"
	return "" if Pens.breed_room(w, defs, "homestead", "goat") == 1.0 else "and there's pasture for a kid"


## Brackenford wants a second pen: on ground all alike it takes the nearest place; with a meadow a
## tile or two further on it goes there; with one six tiles further, it doesn't.
func a_new_pen_leans_to_better_ground() -> String:
	var place := "brackenford"
	var near := false
	var far := false
	for want in [1, 2, 6]:
		var w := _world()
		_season(w, 1)
		var home := Places.area(w, place)
		var plan := Pens.plan(w, defs, place)
		_ground(w, home.grow(14), "grass")
		var plain := Pens.site(w, defs, home, plan, 0, false)
		var old: Rect2i = Livestock._rect(defs, plan.groups[0].structs[0])
		if plain.x < 0:
			return "a site at Brackenford"
		var d0 := Combat.dist(plain + Vector2i.ONE, old.get_center())
		var spot := Vector2i(-1, -1)
		for y in range(old.position.y - 10, old.end.y + 10):
			for x in range(old.position.x - 10, old.end.x + 10):
				var at := Vector2i(x, y)
				var r := Rect2i(at, Vector2i(3, 3))
				if spot.x < 0 and Combat.dist(r.get_center(), old.get_center()) == d0 + int(want) and not r.grow(1).intersects(Rect2i(plain, Vector2i(3, 3))) \
						and Building.placement_problem(w, defs, "pen", at) == "" and Places.on_outskirts(w, home, at) and Places.on_outskirts(w, home, r.end - Vector2i.ONE) \
						and not Pens._on_path(w, r):
					spot = at
		if spot.x < 0:
			continue
		_ground(w, Rect2i(spot, Vector2i(3, 3)), "meadow")
		var got := Pens.site(w, defs, home, plan, 0, false)
		print("  (plain %s, %d off; meadow %s, %d further: %s)" % [plain, d0, spot, want, got])
		if want <= 2:
			if Pens.pasture_on(w, defs, "pen", got) <= 16 and want == 1:
				return "a meadow a tile further on draws the new pen"
			near = near or Pens.pasture_on(w, defs, "pen", got) > 16
		else:
			if got != plain:
				return "one six tiles further doesn't: %s" % got
			far = true
	return "" if near and far else "the scenario: a meadow near by and one far off (%s, %s)" % [near, far]


## The hens moved to a pen of their own a few tiles off: a nest beside the old one is out of their
## reach, so the household wants another, and it goes where they can sit on it; then no more.
func a_nest_goes_beside_the_hens_own_pen() -> String:
	var place := "brackenford"
	var w := _world()
	var home := Places.area(w, place)
	var old: Dictionary = Pens.plan(w, defs, place).groups[0].structs[0]
	var plan := Pens.plan(w, defs, place)
	var at := Pens.site(w, defs, home, plan, 0, false)
	var step := (at - Vector2i(int(old.pos[0]), int(old.pos[1]))).sign() * 2   # (two tiles further than the nearest)
	at += step
	w.add_structure(defs, "nest", Livestock.nest_site(w, defs, home, "nest"))
	var pen: Dictionary = w.add_structure(defs, "pen", at)
	for a in Livestock.owned(w, place):
		if a.animal == "hen":
			a.pos = at + Vector2i.ONE
	Pens.forget(w, place)
	if Livestock.nest_wanted(w, defs, place, home) != "nest":
		return "a nest out of the hens' reach is no nest to them"
	var site := Livestock.nest_site(w, defs, home, "nest", place)
	if not Livestock._rect(defs, pen).grow(1).has_point(site):
		return "the new one goes beside their pen at %s: %s" % [at, site]
	w.add_structure(defs, "nest", site)
	Pens.forget(w, place)
	return "" if Livestock.nest_wanted(w, defs, place, home) == "" else "one in reach is enough"


func a_joined_pen_has_one_mark_in_its_middle() -> String:
	var w := _world()
	var look := Rect2i(PEN_AT - Vector2i(4, 4), Vector2i(12, 12))
	w.add_structure(defs, "pen", PEN_AT)
	_keep(w, "goat", 3)
	_keep(w, "hen", 2)
	var m := Pens.marks(w, defs, look)
	if m.size() != 1 or int(m[0].used) != 14 or int(m[0].given) != 16 or not (m[0].at as Vector2).is_equal_approx(Vector2(PEN_AT) + Vector2(1.5, 1.5)):
		return "one pen, 14 of 16, in its middle: %s" % [m]
	w.add_structure(defs, "pen", PEN_AT + Vector2i(3, 0))
	m = Pens.marks(w, defs, look)
	if m.size() != 1 or int(m[0].used) != 14 or int(m[0].given) != 32 or not (m[0].at as Vector2).is_equal_approx(Vector2(PEN_AT) + Vector2(3.0, 1.5)):
		return "two side by side: one mark between them, 14 of 32: %s" % [m]
	# seen from one end only, it is still the whole pen's
	var part := Pens.marks(w, defs, Rect2i(PEN_AT + Vector2i(5, 0), Vector2i.ONE))
	if part != m:
		return "the same mark from either end: %s" % [part]
	if not Pens.marks(w, defs, Rect2i(PEN_AT - Vector2i(20, 20), Vector2i(3, 3))).is_empty():
		return "none where no pen stands"
	# round a corner, the middle of the lot lies outside them: the mark keeps to their ground
	var ell := [{"type": "pen", "pos": [0, 0]}, {"type": "pen", "pos": [3, 0]}, {"type": "pen", "pos": [6, 0]}, {"type": "pen", "pos": [0, 3]}, {"type": "pen", "pos": [0, 6]}]
	var at := Pens.middle(defs, ell)
	if not ell.any(func(s): return Rect2(Vector2(s.pos[0], s.pos[1]), Vector2(3, 3)).has_point(at)):
		return "a mark on the pen's own ground: %s" % at
	return ""


## The screen reads a pen without touching what the households go by.
func looking_at_a_pen_changes_nothing() -> String:
	var w := _world()
	var pen := w.add_structure(defs, "pen", PEN_AT)
	_keep(w, "goat", 7)
	w._pen_plan.clear()
	var rev: int = w._pen_rev
	Pens.marks(w, defs, Rect2i(0, 0, w.map.width, w.map.height))
	Pens.reading(w, defs, pen)
	Pens.words(w, defs, pen)
	if not w._pen_plan.is_empty() or w._pen_rev != rev:
		return "no household's plan made or dropped by looking"
	Pens.forget(w, "homestead")
	return "" if w._pen_rev != rev else "an animal led in says so to the marks"


func the_words_say_pasture() -> String:
	var w := _world()
	var pen := w.add_structure(defs, "pen", PEN_AT)
	_keep(w, "goat", 3)
	_keep(w, "hen", 2)
	var t := Pens.words(w, defs, pen)
	if t != "14 of 16 pasture used. In it: 3 goats and 2 hens.":
		return t
	_keep(w, "cow", 1)
	t = Pens.words(w, defs, pen)
	if t != "22 of 16 pasture used. In it: 1 cow, 3 goats, and 2 hens. Over its pasture: they share the grass, eat hay and grain for the rest, and have no young.":
		return t
	if Pens.takes_words(defs) != "A hen takes 1, a goat, pig, or sheep 4, and a cow 8.":
		return Pens.takes_words(defs)
	var purpose := Buildings.purpose(defs, "pen")
	var help: String = Help.text("livestock", defs)
	print("  " + purpose)
	for x in [purpose, help]:
		if not "16 pasture" in x or "room for" in String(x).to_lower().get_slice("a pen for each kind", 0) and "a pen has room" in String(x).to_lower():
			return "pasture, not room: %s" % x
	return "" if "more on meadow, and most on fescue meadow" in purpose else "what gives more: %s" % purpose
