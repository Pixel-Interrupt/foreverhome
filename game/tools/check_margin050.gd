extends SceneTree
## 0.50 the margin (the player, a century on: "I'm not really challenged or pressured anymore...
## make sure it scales nicely"): systems/land.gd (the land feels its numbers), years.gd (lean
## and good years, shared across the region), share.gd (pulling your weight). Each is one rule
## for every tier, every household size and the player as anyone. tests/test_margin050.py runs
## it (the century, `--only a_century_skip_ends_with_living_villages`, is its slow test).
##   godot --headless --path game --script res://tools/check_margin050.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Land := preload("res://sim/systems/land.gd")
const Years := preload("res://sim/systems/years.gd")
const Share := preload("res://sim/systems/share.gd")
const Weather := preload("res://sim/systems/weather.gd")
const News := preload("res://sim/systems/news.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")

const HOME := Vector2i(50, 128)
const HUNT := "hunt_small_game"

var defs: Defs
const DEFAULT := [
	# the land
	"ground_gives_less_the_harder_it_is_worked", "worked_ground_recovers_slowly",
	"three_barely_touch_it_sixty_draw_it_down", "a_round_in_the_bubble_reads_its_ground",
	"the_bubble_ranges_for_better_ground", "the_day_step_works_the_best_ground_about_home",
	"stone_and_water_are_not_the_living_land",
	# the years
	"the_years_come_in_runs", "the_same_seed_has_the_same_years", "a_lean_season_is_poorer_and_colder", "a_new_worlds_luck_starts_small",
	"a_household_puts_more_by_when_a_lean_season_is_foretold", "the_signs_are_told",
	# the household
	"in_a_household_of_two_doing_anything_is_enough", "in_a_big_household_a_fair_share_is_wanted",
	"an_idler_is_grumbled_at_asked_then_turned_out", "the_player_can_be_turned_out_too",
	"a_newcomer_has_a_weeks_grace", "those_who_cant_work_are_not_judged", "the_lazy_offer_less_and_try_when_asked",
	"the_day_step_counts_a_working_day", "carrying_the_house_is_thought_well_of",
	# the world
	"a_reload_continues_exactly",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var names: Array = DEFAULT.duplicate()
	if only.size() > 0 and only[0] == "--only":
		names = only.slice(1)
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

## A fresh world in spring, nobody passing by, the far world quiet, an ordinary year.
func _world(seed := 7) -> World:
	var w := World.new()
	w.found(defs, seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.far = {}
	w.time = 243 * Clock.DAY + 10 * Clock.HOUR   # spring of the fifth year: past a new world's kinder first years (Years ramp_days)
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	_set_years(w, 0.0, 0.0)
	return w


func _set_years(w: World, now: float, next: float) -> void:
	w.entities[w.homestead].ai["years"] = {"s": Years.season_index(w, defs), "z": [roundi(now * 1000.0), roundi(next * 1000.0)]}


func _who(w: World, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func _place(w: World, id: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == id:
			return p
	return {}


## A forest tile beside home a gatherer could work.
func _forest(w: World) -> Vector2i:
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := HOME + Vector2i(dx, dy)
				if w.map.has_tag(p, "forest") and w.map.walkable(p):
					return p
	return Vector2i(-1, -1)


## Rounds that put a square at `k` times what it bears a day (the memory's mean).
func _press(w: World, pid: String, cell: int, k: float) -> void:
	var sp := Land.spec(defs, pid)
	var want: float = k * Land.bears(w, defs, pid, cell) * float(sp[2]) / 24.0
	Land.draw(w, defs, pid, cell, maxf(0.0, want - Land.pressure(w, defs, pid, cell)))


func _members(w: World, id: String) -> Array:
	return Share.household(w, id)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


# --- the land ----------------------------------------------------------------------------------

func ground_gives_less_the_harder_it_is_worked() -> String:
	# 0.57: snaring also takes rabbits (Wildlife.drawn), and a snare yields by how many are
	# left; `_press` sets a whole memory's rounds down at once, which empties a square's
	# rabbits far faster than any working of it would. The curve measured here is the land's
	# own; the rabbits' share is check_herd057's. So no rabbits are taken here.
	var kinds: Dictionary = defs.config["wildlife"]["kinds"]
	var was := {}
	for kind in kinds:
		was[kind] = kinds[kind].get("per_round", 1.0)
		kinds[kind]["per_round"] = 0.0
	var msg := _ground_gives_less()
	for kind in was:
		kinds[kind]["per_round"] = was[kind]
	return msg


func _ground_gives_less() -> String:
	var w := _world()
	var p := _forest(w)
	var cell := Land.cell_of(w, defs, p)
	if Land.tiles(w, defs, "forest", cell) <= 0:
		return "no forest ground at %s" % p
	if absf(Land.mult_at(w, defs, HUNT, p) - 1.0) > 1e-6:
		return "untouched ground in an ordinary year should give in full (%.3f)" % Land.mult_at(w, defs, HUNT, p)
	var last := 1.0
	var at := {}
	for k in [0.1, 0.3, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0]:
		_press(w, HUNT, cell, k)
		var m := Land.mult_at(w, defs, HUNT, p)
		if m > last + 1e-6:
			return "yield should only fall as pressure rises (k %.1f: %.3f after %.3f)" % [k, m, last]
		last = m
		at[k] = m
	if at[0.1] < 0.97:
		return "a light touch should barely tell (%.3f at a tenth of what it bears)" % at[0.1]
	if absf(at[1.0] - 0.5) > 0.03:
		return "taking what it bears should halve it (%.3f)" % at[1.0]
	if at[5.0] > float(Land.cfg(defs).floor) + 1e-6:
		return "worked out, a square gives its floor (%.3f)" % at[5.0]
	return ""


func worked_ground_recovers_slowly() -> String:
	var w := _world()
	var p := _forest(w)
	var cell := Land.cell_of(w, defs, p)
	_press(w, HUNT, cell, 2.0)
	var m0 := Land.mult_at(w, defs, HUNT, p)
	w.time += 7 * Clock.DAY
	var m7 := Land.mult_at(w, defs, HUNT, p)
	w.time += 53 * Clock.DAY
	var m60 := Land.mult_at(w, defs, HUNT, p)
	if not (m0 < m7 and m7 < m60):
		return "left alone it should come back (%.2f, a week %.2f, two seasons %.2f)" % [m0, m7, m60]
	if m7 > 0.5:
		return "a week's rest shouldn't undo hard work (%.2f)" % m7
	if m60 < 0.85:
		return "a year's rest should all but mend it (%.2f)" % m60
	return ""


## The abstract household model: a household of `n` takes 0.7 rounds of game a head a day
## for `days` (a third of what they eat: they fish and pick too), laid down at each day's turn.
func _household_yield(n: int, days: int) -> float:
	var w := _world()
	var place := _place(w, "homestead")
	var y := 1.0
	for d in days:
		y = Land.abstract_yield(w, defs, "homestead", HUNT)
		Land.draw_abstract(w, defs, "homestead", HUNT, 0.7 * n)
		w.time += Clock.DAY
		Land.day(w, defs)
	return y


func three_barely_touch_it_sixty_draw_it_down() -> String:
	var y3 := _household_yield(3, 60)
	var y17 := _household_yield(17, 60)
	var y60 := _household_yield(60, 60)
	print("  a year's snaring about home: 3 people %.2f, 17 people %.2f, 60 people %.2f of untouched ground" % [y3, y17, y60])
	if y3 < 0.85:
		return "three people should barely touch it (%.2f)" % y3
	if not (y60 < y17 and y17 < y3):
		return "more people, less a round (%.2f, %.2f, %.2f)" % [y3, y17, y60]
	if y60 > 0.65:
		return "sixty should draw it well down (%.2f)" % y60
	return ""


func a_round_in_the_bubble_reads_its_ground() -> String:
	var counts := []
	for worked in [false, true]:
		var w := _world()
		var hale = _who(w, "Hale")
		var p := _forest(w)
		hale.pos = p
		hale.action = null
		hale.inventory = []
		if worked:
			_press(w, HUNT, Land.cell_of(w, defs, p), 5.0)
		var got := 0
		for i in 40:
			w.depleted = {}
			if Inventory.count(hale.inventory, "sling") == 0:   # 0.96: hunting needs a sling or a bow in hand (0.91: a snare)
				Inventory.add(hale.inventory, "sling", 1)
				w.ledger_change("sling", 1)
			var c := Work.check(w, defs, hale, HUNT)
			if c.why != "":
				return "Hale can't snare at %s: %s" % [p, c.why]
			Work._complete(w, defs, hale, HUNT, c.source)
			got += Inventory.count(hale.inventory, "raw_meat")
			Inventory.take(hale.inventory, "raw_meat", 999)
		counts.append(got)
	print("  forty rounds of snaring: %d meat on fresh ground, %d on worked-out ground" % counts)
	if counts[1] * 3 > counts[0]:
		return "worked-out ground should give a fraction (%d against %d)" % [counts[1], counts[0]]
	var w2 := _world()
	var p2 := _forest(w2)
	var before := Land.pressure(w2, defs, HUNT, Land.cell_of(w2, defs, p2))
	var h2 = _who(w2, "Hale")
	h2.pos = p2
	if Inventory.count(h2.inventory, "sling") == 0:   # 0.96 (0.91: a snare)
		Inventory.add(h2.inventory, "sling", 1)
		w2.ledger_change("sling", 1)
	Work._complete(w2, defs, h2, HUNT, Work.check(w2, defs, h2, HUNT).source)
	if absf(Land.pressure(w2, defs, HUNT, Land.cell_of(w2, defs, p2)) - before - 1.0) > 0.01:
		return "a round should be taken from its square"
	return ""


func the_bubble_ranges_for_better_ground() -> String:
	var w := _world()
	var p := _forest(w)
	var near := AI._nearest_tag_spot(w, defs, p, "forest", HUNT)
	if near.x < 0 or (near - p).length() > 3.0:
		return "on untouched ground the nearest spot should do (%s from %s)" % [near, p]
	var c := Land.cell_size(defs)
	for dy in range(-2, 3):   # the squares about home worked out
		for dx in range(-2, 3):
			var q := p + Vector2i(dx * c, dy * c)
			if q.x >= 0 and q.y >= 0 and q.x < w.map.width and q.y < w.map.height:
				var cell := Land.cell_of(w, defs, q)
				if Land.tiles(w, defs, "forest", cell) > 0:
					_press(w, HUNT, cell, 4.0)
	var far := AI._nearest_tag_spot(w, defs, p, "forest", HUNT)
	if far.x < 0:
		return "with worked ground about, there is still better ground within reach"
	if Land.poor(w, defs, HUNT, far):
		return "they should go to better ground (%s gives %.2f)" % [far, Land.mult_at(w, defs, HUNT, far)]
	if (far - p).length() <= 2.0 * c:
		return "better ground is further off (%s, %.0f tiles)" % [far, (far - p).length()]
	print("  worked out about home: off to %s, %.0f tiles, ground there %.2f" % [far, (far - p).length(), Land.mult_at(w, defs, HUNT, far)])
	return ""


func the_day_step_works_the_best_ground_about_home() -> String:
	var w := _world()
	var place := _place(w, "homestead")
	var pe = w.entities[int(w.place_ids["homestead"])]   # 1.1 (reach_border): a household works within its reach, so a wide border
	if not pe.ai.has("cw"):                              # takes in ground past the 40 tiles worked out below
		pe.ai["cw"] = {}
	pe.ai.cw["r"] = 50
	var y0 := Land.abstract_yield(w, defs, "homestead", HUNT)
	if y0 < 0.95:
		return "an untouched day's ground should give in full (%.2f)" % y0
	# the near ground worked out: the household goes further for it, and a round gives less
	for it in Land.zone(w, defs, place, "forest"):
		if float(it[2]) <= 40.0:
			_press(w, HUNT, int(it[0]), 4.0)
	w.time += Clock.DAY
	Land.day(w, defs)
	var y1 := Land.abstract_yield(w, defs, "homestead", HUNT)
	if y1 >= y0 or y1 < 0.3:
		return "worked out near home, the day's ground is further and gives less, not nothing (%.2f, untouched %.2f)" % [y1, y0]
	# what they take lands on the ground they worked, at the day's turn
	Land.draw_abstract(w, defs, "homestead", HUNT, 10.0)
	var before := 0.0
	for it in Land.zone(w, defs, place, "forest"):
		before += Land.pressure(w, defs, HUNT, int(it[0]))
	w.time += Clock.DAY
	var faded := 0.0
	for it in Land.zone(w, defs, place, "forest"):
		faded += Land.pressure(w, defs, HUNT, int(it[0]))
	Land.day(w, defs)
	var after := 0.0
	for it in Land.zone(w, defs, place, "forest"):
		after += Land.pressure(w, defs, HUNT, int(it[0]))
	if absf(after - faded - 10.0) > 0.05:
		return "ten rounds should be laid on the day's ground (%.2f)" % (after - faded)
	return ""


func stone_and_water_are_not_the_living_land() -> String:
	for pid in ["quarry_stone", "mine_ore", "draw_water", "search_ruin"]:
		if Land.wild(defs, pid):
			return "%s isn't the living land's" % pid
	for pid in ["forage_berries", "forage_mushrooms", "dig_roots", HUNT, "catch_fish", "chop_firewood", "cut_thatch", "cut_hay"]:
		if not Land.wild(defs, pid):
			return "%s should be" % pid
	return ""


# --- the years ---------------------------------------------------------------------------------

func _seasons(seed: int, n: int) -> Array:
	var w := World.new()
	w.found(defs, seed, "2026-01-01T00:00:00Z")
	var out := []
	var sd := int(defs.config.calendar.season_days)
	for i in n:
		w.time = (i + 1) * sd * Clock.DAY + Clock.HOUR
		Years.advance(w, defs)
		out.append(Years.z_now(w))
	return out


func the_years_come_in_runs() -> String:
	var z := _seasons(11, 800)
	var mean := 0.0
	for v in z:
		mean += v
	mean /= z.size()
	var sd := 0.0
	var lag := 0.0
	for i in z.size():
		sd += (z[i] - mean) * (z[i] - mean)
		if i > 0:
			lag += (z[i] - mean) * (z[i - 1] - mean)
	var rho := lag / sd
	sd = sqrt(sd / z.size())
	var run := 0
	var longest := 0
	for v in z:
		run = run + 1 if Years.word(defs, v) == "lean" else 0
		longest = maxi(longest, run)
	print("  800 seasons: mean %+.2f, spread %.2f, season to season %.2f, the longest lean run %d seasons" % [mean, sd, rho, longest])
	var persist := float(Years.cfg(defs).persist)
	if absf(rho - persist) > 0.1:
		return "seasons should follow each other (%.2f against %.2f)" % [rho, persist]
	if sd < 0.7 or sd > 1.3 or absf(mean) > 0.35:
		return "an ordinary spread about nothing (%.2f, %+.2f)" % [sd, mean]
	if longest < 4:
		return "a run of lean seasons (a lean year) should happen in two centuries (longest %d)" % longest
	return ""


func the_same_seed_has_the_same_years() -> String:
	var a := _seasons(5, 40)
	var b := _seasons(5, 40)
	var c := _seasons(6, 40)
	if a != b:
		return "the same seed should give the same seasons"
	if a == c:
		return "another seed, other seasons"
	return ""


func a_lean_season_is_poorer_and_colder() -> String:
	var w := _world()
	var p := _forest(w)
	var m0 := Land.mult_at(w, defs, HUNT, p)
	_set_years(w, -1.5, -1.0)
	var m1 := Land.mult_at(w, defs, HUNT, p)
	var c := Years.cfg(defs)
	var want := clampf(1.0 - float(c.land) * 1.5, float(c.least), 1.0)
	if absf(m1 - want) > 1e-3 or m1 >= m0:
		return "a lean season's land gives %.2f (should be %.2f)" % [m1, want]
	if absf(Years.crop_mult(w, defs) - clampf(1.0 - float(c.crops) * 1.5, float(c.least), 1.0)) > 1e-3:
		return "and its harvest less (%.2f)" % Years.crop_mult(w, defs)
	# the air: a day's swing drawn on a lean winter's day is the season's cold colder
	var cal: Dictionary = defs.config.calendar
	var winter_day: int = 240 + 3 * int(cal.season_days) + 2
	var offs := []
	for z in [0.0, -1.5]:
		var w2 := _world()
		w2.time = (winter_day - 1) * Clock.DAY + 23 * Clock.HOUR
		w2.weather = {"day": winter_day - 1, "offset": 0.0, "sky": "fair", "dry": 0}
		w2.entities[w2.homestead].ai["years"] = {"s": winter_day / int(cal.season_days), "z": [roundi(z * 1000.0), 0]}   # (this season's already drawn)
		w2.time = winter_day * Clock.DAY + Clock.HOUR
		Weather.update(w2, defs)
		offs.append(float(w2.weather.offset))
	var cold := float(c.cold_c.winter) * -1.5
	if absf((offs[1] - offs[0]) - cold) > 1e-3:
		return "a lean winter's day should be %.1f°C colder (%.2f)" % [-cold, offs[1] - offs[0]]
	return ""


func a_new_worlds_luck_starts_small() -> String:
	var w := _world()
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR
	_set_years(w, -2.0, -2.0)
	var early := Years.land_mult(w, defs)
	w.time = 243 * Clock.DAY + 10 * Clock.HOUR
	_set_years(w, -2.0, -2.0)
	var later := Years.land_mult(w, defs)
	if early < 0.97 or later > 0.6:
		return "a new world's first seasons should be near ordinary (%.2f), its later ones not (%.2f)" % [early, later]
	return ""


func a_household_puts_more_by_when_a_lean_season_is_foretold() -> String:
	var w := _world()
	w.time = 257 * Clock.DAY + 10 * Clock.HOUR   # summer: they're putting by for winter
	var hale = _who(w, "Hale")
	Priorities._cache.clear()
	var want0 := float(Priorities.of(w, defs, hale).get("food", {}).get("want", 0.0))
	_set_years(w, 0.0, -1.5)
	Priorities._cache.clear()
	var want1 := float(Priorities.of(w, defs, hale).get("food", {}).get("want", 0.0))
	var target0 := Chronicle._food_target(w, defs, Places.area(w, "homestead"))
	_set_years(w, 0.0, 0.0)
	var target_plain := Chronicle._food_target(w, defs, Places.area(w, "homestead"))
	print("  food wanted in store: %.0f in an ordinary run, %.0f with a lean one foretold (day step %.0f / %.0f)" % [want0, want1, target_plain, target0])
	if want0 <= 0.0 or want1 < want0 * 1.5:
		return "a lean season foretold should have them want much more put by (%.0f against %.0f)" % [want1, want0]
	if target0 < target_plain * 1.5:
		return "and the day step's household the same (%.0f against %.0f)" % [target0, target_plain]
	return ""


func the_signs_are_told() -> String:
	var w := _world()
	_set_years(w, 0.0, -1.2)
	var pc := w.pc_entity()
	var seen := w.events.size()
	News.day(w, defs)
	for m in _members(w, "homestead"):
		var knows := false
		for it in m.ai.get("news", []):
			if String(it.k) == "year" and String(it.s) == "lean":
				knows = true
		if not knows:
			return "%s should know the signs are bad" % m.name
		if News.dread(w, m) <= 1.0:
			return "%s should dread it (food worth more)" % m.name
	var told := false
	for i in range(seen, w.events.size()):
		if String(w.events[i].kind) == "heard" and int(w.events[i].who[0]) == pc.id and String(w.events[i].data.k) == "year":
			told = int(w.events[i].who[1]) >= 0
	if not told:
		return "the player should be told by a housemate"
	var w2 := _world()
	_set_years(w2, 0.0, 0.1)
	News.day(w2, defs)
	for m in _members(w2, "homestead"):
		for it in m.ai.get("news", []):
			if String(it.k) == "year":
				return "an ordinary season foretold is no news"
	return ""


# --- the household -----------------------------------------------------------------------------

## Someone's figure and today's work both set to `hours` (the reckoning folds today in).
func _set_share(e, hours: float) -> void:
	var s: Dictionary = e.ai.get("share", {})
	s["w"] = roundi(hours * 100.0)
	s["t"] = roundi(hours * 100.0)
	e.ai["share"] = s


func _lose(w: World, name: String) -> void:
	var e = _who(w, name)
	for b in Social.bonds_of(w, e.id, "home"):
		Social.end(w, b, "a check")
	e.bed = null
	e.pos = Vector2i(200, 200)
	w._home_cache = {}


func in_a_household_of_two_doing_anything_is_enough() -> String:
	var w := _world()
	_lose(w, "Tamsin")
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	if _members(w, "homestead").size() != 2:
		return "a household of two (%d)" % _members(w, "homestead").size()
	var before := Social.opinion(w, hale.id, pc.id)
	for d in 20:
		_set_share(hale, 7.0)
		_set_share(pc, 1.0)
		Share.day(w, defs)
	var st := Share.status(w, defs, pc)
	if String(st.state) == "idle" or Social.opinion(w, hale.id, pc.id) < before - 1e-6:
		return "an hour a day in a house of two should do (%s, regard %.1f -> %.1f)" % [st.state, before, Social.opinion(w, hale.id, pc.id)]
	print("  a house of two, the player an hour a day to Hale's seven: \"%s\"" % st.line)
	return ""


func in_a_big_household_a_fair_share_is_wanted() -> String:
	var w := _world()
	var home := Places.area(w, "homestead")
	for i in 14:   # seventeen at home
		var e = Chronicle._new_adult(w, defs, "Extra%d" % i, w.time - 25 * Clock.year_seconds(defs.config.calendar), "homestead")
	var pc := w.pc_entity()
	for d in 3:
		for e in _members(w, "homestead"):
			_set_share(e, 6.0 if e.id != pc.id else 1.0)
		Share.day(w, defs)
	var st := Share.status(w, defs, pc)
	if String(st.state) != "idle":
		return "an hour a day in a house of seventeen should be idle (%s, %.2f of fair)" % [st.state, float(st.ratio)]
	for d in 3:
		for e in _members(w, "homestead"):
			_set_share(e, 6.0 if e.id != pc.id else 4.0)
		Share.day(w, defs)
	st = Share.status(w, defs, pc)
	if String(st.state) == "idle":
		return "four hours a day to their six should pull their weight (%.2f of fair)" % float(st.ratio)
	print("  a house of seventeen: an hour a day is idle, four is \"%s\"" % st.line)
	return ""


func an_idler_is_grumbled_at_asked_then_turned_out() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var pc := w.pc_entity()
	var seen := w.events.size()
	var r0 := Social.opinion(w, tamsin.id, hale.id)
	var asked := -1
	var out := -1
	var c: Dictionary = Share.cfg(defs)
	for d in 60:
		_set_share(pc, 5.0)
		_set_share(tamsin, 5.0)
		_set_share(hale, 0.0)
		Share.day(w, defs)
		w.time += Clock.DAY
		for i in range(seen, w.events.size()):
			var ev: Dictionary = w.events[i]
			if String(ev.kind) == "asked_share" and int(ev.who[0]) == hale.id and asked < 0:
				asked = d + 1
			if String(ev.kind) == "turned_out" and int(ev.who[0]) == hale.id and out < 0:
				out = d + 1
		seen = w.events.size()
		if out >= 0:
			break
	var r1 := Social.opinion(w, tamsin.id, hale.id)
	print("  Hale idle: asked on day %d, turned out on day %d; Tamsin's regard %.0f -> %.0f; now lives at %s" % [asked, out, r0, r1, Places.home_id(w, hale)])
	if r1 >= r0:
		return "housemates should think less of an idler"
	if asked != int(c.ask_after):
		return "asked on day %d, not %d" % [asked, int(c.ask_after)]
	if out < int(c.turn_out_after):
		return "turned out too soon (day %d)" % out
	if out < 0:
		return "a long idler should lose their place"
	if Places.home_id(w, hale) == "homestead":
		return "and leave"
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "the world after: %s" % problems
	return ""


func the_player_can_be_turned_out_too() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var gone := false
	for d in 80:
		_set_share(pc, 0.0)
		_set_share(tamsin, 5.0)
		_set_share(hale, 5.0)
		Share.day(w, defs)
		w.time += Clock.DAY
		if Places.home_id(w, pc) == "":
			gone = true
			break
	if not gone:
		return "an idle player should lose their place in the end (regard %.0f, %.0f; %s)" % [Social.opinion(w, hale.id, pc.id), Social.opinion(w, tamsin.id, pc.id), pc.ai.get("share", {})]
	if pc.bed != null:
		return "and their bed"
	# the world goes on: a few hours live
	w.time = (Clock.day(w.time)) * Clock.DAY + 9 * Clock.HOUR
	for h in 4:
		Sim.run(w, defs, Clock.HOUR)
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "the world after: %s" % problems
	return ""


func a_newcomer_has_a_weeks_grace() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	pc.ai.erase("share")
	var grace := int(Share.cfg(defs).days)
	var r0 := Social.opinion(w, hale.id, pc.id)
	for d in grace + 1:
		_set_share(hale, 6.0)
		_set_share(tamsin, 6.0)
		Share.day(w, defs)
		if d < grace and Social.opinion(w, hale.id, pc.id) < r0 - 1e-6:
			return "a figure only begun shouldn't be held against them (day %d)" % (d + 1)
	for d in 3:
		_set_share(hale, 6.0)
		_set_share(tamsin, 6.0)
		Share.day(w, defs)
	if Social.opinion(w, hale.id, pc.id) >= r0:
		return "after the grace, doing nothing is noticed"
	return ""


func those_who_cant_work_are_not_judged() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var pc := w.pc_entity()
	var cases := {
		"old": func(e): e.born = w.time - 90 * Clock.year_seconds(defs.config.calendar),
		"in a bad spell": func(e): e.in_break = true,
		"away on a call": func(e): e.ai["calling"] = {"to": pc.id},
	}
	for what in cases:
		var w2 := _world()
		var h2 = _who(w2, "Hale")
		var t2 = _who(w2, "Tamsin")
		var p2 := w2.pc_entity()
		cases[what].call(h2)
		var r0 := Social.opinion(w2, t2.id, h2.id)
		for d in 10:
			_set_share(p2, 5.0)
			_set_share(t2, 5.0)
			_set_share(h2, 0.0)
			Share.day(w2, defs)
		if Social.opinion(w2, t2.id, h2.id) < r0 - 1e-6 or int(h2.ai.get("share", {}).get("i", 0)) > 0:
			return "someone %s shouldn't be grumbled at" % what
	return ""


func the_lazy_offer_less_and_try_when_asked() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	hale.ai["traits"] = ["lazy", "caring"]
	var m := Share.work_mult(w, defs, hale)
	var want := 1.0
	for t in hale.ai.traits:
		want *= float(load("res://sim/systems/traits.gd").def_of(defs, t).get("work", 1.0))
	if absf(m - want) > 1e-6 or m >= 1.0:
		return "the lazy offer less (%.2f)" % m
	hale.ai["share"] = {"w": 0, "t": 0, "asked_until": w.time + Clock.DAY}
	if Share.work_mult(w, defs, hale) < 1.0:
		return "asked lately, they try"
	hale.ai.erase("share")
	# in the day step: their working day is shorter
	var tam = _who(w, "Tamsin")
	tam.ai["traits"] = ["steady", "caring"]
	Skip.begin(w, defs)
	Chronicle.day(w, defs)
	var hw := Share.figure(hale)
	var tw := Share.figure(tam)
	print("  a day in the day step: lazy Hale %.1f h, Tamsin %.1f h" % [hw, tw])
	if hw >= tw * 0.8:
		return "a lazy day step offers less (%.1f against %.1f)" % [hw, tw]
	return ""


func the_day_step_counts_a_working_day() -> String:
	var w := _world()
	Skip.begin(w, defs)
	for d in 3:
		Chronicle.day(w, defs)
	for e in _members(w, "homestead"):
		var f := Share.figure(e)
		var full: float = float(defs.config.chronicle.work_hours_per_day) * Share.work_mult(w, defs, e)
		if f < full * 0.5 or f > full * 1.05:
			return "%s's figure %.1f h against a working day of %.1f" % [e.name, f, full]
	return ""


func carrying_the_house_is_thought_well_of() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var pc := w.pc_entity()
	var r0 := Social.opinion(w, hale.id, pc.id)
	for d in 5:
		_set_share(pc, 9.0)
		_set_share(tamsin, 4.0)
		_set_share(hale, 4.0)
		Share.day(w, defs)
	if Social.opinion(w, hale.id, pc.id) <= r0:
		return "carrying the house should be thought well of (%.1f -> %.1f)" % [r0, Social.opinion(w, hale.id, pc.id)]
	if String(Share.status(w, defs, pc).state) != "carries":
		return "and said so (%s)" % Share.status(w, defs, pc).state
	return ""


# --- the world -------------------------------------------------------------------------------

func a_reload_continues_exactly() -> String:
	var w := _world()
	var p := _forest(w)
	_press(w, HUNT, Land.cell_of(w, defs, p), 1.5)
	_set_years(w, -0.8, -1.1)
	for h in 16:
		Sim.run(w, defs, Clock.HOUR)
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	for h in 16:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
	if _form(w) != _form(w2):
		return "a reloaded world should go on exactly as the one it was saved from"
	if w.entities[w.homestead].ai.get("land", {}).is_empty():
		return "the land's book should be kept"
	return ""


## Slow (tests/test_margin050.py): a century skipped on a fresh world ends with living villages.
func a_century_skip_ends_with_living_villages() -> String:
	var w := World.new()
	w.found(defs, 11, "2026-01-01T00:00:00Z")
	Skip.begin(w, defs)
	var t0 := Time.get_ticks_msec()
	var lean := 0
	Chronicle.run_days(w, defs, 100 * Clock.year_days(defs.config.calendar), func(d):
		if d % 15 == 0 and Years.word(defs, Years.z_now(w)) == "lean":
			lean += 1)
	var by := {}
	for e in w.living_people():
		if e.kind == "person" and e.alive:
			var h := Places.home_id(w, e)
			if h != "" and not Places.is_group_home(h):
				by[h] = int(by.get(h, 0)) + 1
	print("  a century: %d s; alive by place %s; %d lean seasons" % [(Time.get_ticks_msec() - t0) / 1000, by, lean])
	var villages := 0
	for k in by:
		if int(by[k]) >= 2:
			villages += 1
	if villages < 2:
		return "the world should go on: villages with people at the end (%s)" % by
	return ""
