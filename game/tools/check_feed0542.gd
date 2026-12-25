extends SceneTree
## 0.54.2 the herd's feed in figures (playtest: "10 days of food for the goats and chickens... an
## indicator of how much hay and barley I need to bring in for winter"): `Livestock.feed_pools`
## and view/feed_words.gd, read against the day step's own feeding. tests/test_feed0542.py runs it.
##   godot --headless --path game --script res://tools/check_feed0542.gd [-- --show]
## --show prints a fresh world's homestead and Brackenford lines through the year as well.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Chores := preload("res://view/chores.gd")
const FeedWords := preload("res://view/feed_words.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Clock := preload("res://sim/core/clock.gd")

const FEED := ["hay", "barley", "barley_seed", "oats"]   # 0.70: oats feed goats, sheep and hens

var defs: Defs
var sd := 15


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	sd = int(defs.config.calendar.season_days)
	if "--show" in OS.get_cmdline_user_args():
		_show()
	var failed := 0
	for name in ["the_days_figure_is_the_stores_over_the_herd", "grazing_says_so_and_what_it_would_last",
			"the_winter_want_and_shortfall_by_kind", "what_is_left_of_winter_and_the_young", "the_seed_reserve_is_not_feed",
			"the_figure_is_what_the_day_step_feeds", "the_boards_short_is_the_fodder_jobs_short", "the_board_shows_it_late_summer_to_winter",
			"the_cat_finds_its_own", "a_feed_both_eat_is_counted_once"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A fresh world at a season's day (1-based), 10:00.
func _world(season: String, day := 1) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	_at(w, season, day)
	return w


func _at(w: World, season: String, day: int) -> void:
	var i: int = defs.config.calendar.seasons.find(season)
	w.time = (i * sd + day - 1) * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


## Every store at a place emptied of feed, then `put` ({item: qty}) into its first store, and
## any of `second` into the last (feed is counted in every store at home).
func _stock(w: World, place: String, put: Dictionary, second := {}) -> Array:
	var stores := Places.stores(w, defs, Places.area(w, place))
	for s in stores:
		for item in FEED:
			var n := Inventory.count(s.storage, item)
			if n > 0:
				Inventory.take(s.storage, item, n)
				w.ledger_change(item, -n)
	for item in put:
		Inventory.add(stores[0].storage, item, int(put[item]))
		w.ledger_change(item, int(put[item]))
	for item in second:
		Inventory.add(stores[stores.size() - 1].storage, item, int(second[item]))
		w.ledger_change(item, int(second[item]))
	return stores


## The place's herd made `heads` ({kind: n}) of grown animals: the others die, more are kept.
func _herd(w: World, place: String, heads: Dictionary) -> void:
	var area := Places.area(w, place)
	var seen := {}
	for a in Livestock.owned(w, place):   # (in id order)
		seen[a.animal] = int(seen.get(a.animal, 0)) + 1
		if int(seen[a.animal]) > int(heads.get(a.animal, 0)):
			a.alive = false
			a.died = w.time
	for kind in heads:
		while Livestock.owned(w, place).filter(func(b): return b.animal == kind).size() < int(heads[kind]):
			Livestock.keep(w, defs, kind, place, Livestock.herd_spot(w, defs, place, area.get_center()), 2)


func _pool(w: World, place: String, item: String) -> Dictionary:
	for p in Livestock.feed_pools(w, defs, place).pools:
		if p.items.has(item):
			return p
	return {}


func _texts(rows: Array) -> String:
	return "\n".join(rows.map(func(r): return "%s %s" % [r[0], r[1]]))


# --- the checks -------------------------------------------------------------------------------

func the_days_figure_is_the_stores_over_the_herd() -> String:
	var w := _world("winter", 3)
	_herd(w, "homestead", {"goat": 3, "hen": 4})
	# 0.57 (barley counted once): barley is people's food too, so the hens' figure counts no
	# more of it than the winter they still have to be fed through wants (`claim`); the rest is
	# the people's. 40 put by, the rest of winter wants 24: 12 days, not 20.
	var stores := _stock(w, "homestead", {"hay": 12, "barley": 40}, {"hay": 3})
	var goats := _pool(w, "homestead", "hay")
	var hens := _pool(w, "homestead", "barley")
	if goats.is_empty() or hens.is_empty():
		return "pools for hay and barley: %s" % [Livestock.feed_pools(w, defs, "homestead")]
	if int(goats.have) != 15 or not is_equal_approx(float(goats.now), 3.0) or int(hens.want) != 24 or int(hens.have) != 24 \
			or int(hens.claim.get("barley", 0)) != 24 or not is_equal_approx(float(hens.now), 2.0):
		return "goats %s, hens %s (stores %d)" % [goats, hens, stores.size()]
	var d: String = FeedWords.days(w, defs, "homestead")[0]
	if not "about 5 days of hay or oats for the 3 goats" in d or not "about 12 days of barley, seed, or oats for the 4 hens" in d:
		return "per kind when the days differ: %s" % d
	_stock(w, "homestead", {"hay": 30, "barley": 24})   # 10 and 12 days: one figure
	d = FeedWords.days(w, defs, "homestead")[0]
	if d != "about 10 days of feed for the 3 goats and 4 hens":
		return "one figure when alike: %s" % d
	_stock(w, "homestead", {"barley": 24})
	d = FeedWords.days(w, defs, "homestead")[0]
	return "" if d.begins_with("no hay or oats for the 3 goats") else "none put by: %s" % d


func grazing_says_so_and_what_it_would_last() -> String:
	var w := _world("summer", 4)
	_herd(w, "homestead", {"goat": 2})
	_stock(w, "homestead", {"hay": 9})
	var p := _pool(w, "homestead", "hay")
	if float(p.now) != 0.0 or int(p.starts_in) != sd - 3 + sd or String(p.season) != "winter" or int(p.days) != sd:
		return "summer day 4: %s" % [p]
	var d: String = FeedWords.days(w, defs, "homestead")[0]
	return "" if d == "the 2 goats are grazing: no feed needed till winter (9 hay or oats put by, about 4 days of it then)" else d


func the_winter_want_and_shortfall_by_kind() -> String:
	var w := _world("autumn", 1)
	_herd(w, "homestead", {"goat": 3, "hen": 4})
	_stock(w, "homestead", {"hay": 40, "barley": 70})
	var g := _pool(w, "homestead", "hay")
	var h := _pool(w, "homestead", "barley")
	if int(g.want) != 3 * sd or int(g.short) != 3 * sd - 40 or int(h.want) != ceili(4 * 0.5 * sd) or int(h.short) != 0:
		return "goats %s hens %s" % [g, h]
	var line: Array = FeedWords.winter(w, defs, "homestead")
	# 0.57 (barley counted once): of the 70 barley the hens' figure has only what their winter
	# wants (30); the rest is the people's food. Enough either way: the short is from all of it.
	var want := "For winter: goats want about 45 hay or oats (have 40: bring in 5 more); hens about 30 barley, seed, or oats (have 30: enough)."
	if String(line[0]) != want or line[1] != FeedWords.Palette.HEARTH:
		return "the line: %s" % [line]
	_stock(w, "homestead", {"hay": 45, "barley": 70})
	line = FeedWords.winter(w, defs, "homestead")
	return "" if line[1] == FeedWords.Palette.GOOD and String(line[0]).contains("have 45: enough") else "covered: %s" % [line]


func what_is_left_of_winter_and_the_young() -> String:
	var w := _world("winter", 6)
	_herd(w, "homestead", {"goat": 2})
	var kid := Livestock.keep(w, defs, "goat", "homestead", Livestock.herd_spot(w, defs, "homestead", Places.area(w, "homestead").get_center()), 2)
	Livestock._newborn(w, defs, kid)
	_stock(w, "homestead", {"hay": 12})
	var g := _pool(w, "homestead", "hay")
	var left := sd - 6   # winter day 6's round given at the day's turn: days 7 to the end
	if int(g.starts_in) != 0 or int(g.days) != left + 1 or int(g.cover) != left or int(g.heads.goat) != 3 or int(g.want) != 3 * left or int(g.short) != 3 * left - 12:
		return "winter day 6, two goats and a kid: %s" % [g]
	var line: String = FeedWords.winter(w, defs, "homestead")[0]
	if not line.begins_with("For the rest of winter (%d more days): goats want about %d hay or oats (have 12: bring in %d more)" % [left, 3 * left, 3 * left - 12]):
		return line
	kid.needs["food"] = 40.0   # hungry now: its round today is still to give
	g = _pool(w, "homestead", "hay")
	if int(g.want) != 3 * left + 1:
		return "one hungry now: %s" % [g]
	_at(w, "winter", sd)
	for a in Livestock.owned(w, "homestead"):
		a.needs["food"] = 90.0
	line = FeedWords.winter(w, defs, "homestead")[0]
	return "" if line == "For the last day of winter: goats want no more (have 12)." else line


func the_seed_reserve_is_not_feed() -> String:
	var w := _world("winter", 1)
	_herd(w, "homestead", {"hen": 2})
	_stock(w, "homestead", {"barley_seed": Livestock.SEED_RESERVE + 3})
	var h := _pool(w, "homestead", "barley_seed")
	if int(h.have) != 3:
		return "seed beyond the reserve only: %s" % [h]
	_stock(w, "homestead", {"barley_seed": Livestock.SEED_RESERVE - 2})
	h = _pool(w, "homestead", "barley_seed")
	return "" if int(h.have) == 0 else "under the reserve: %s" % [h]


## The days figure against the day step itself: a winter fed from the stores lasts as long as said.
func the_figure_is_what_the_day_step_feeds() -> String:
	var w := _world("winter", 1)
	_herd(w, "homestead", {"goat": 2, "hen": 2})
	_stock(w, "homestead", {"hay": 8, "barley": 4})
	for a in Livestock.owned(w, "homestead"):
		a.needs["food"] = 100.0
	var g := _pool(w, "homestead", "hay")
	var h := _pool(w, "homestead", "barley")
	var gd := int(float(g.have) / float(g.now))
	var hd := int(float(h.have) / float(h.now))
	var place: Dictionary = {}
	for pl in w.map.places:
		if pl.id == "homestead":
			place = pl
	var members := Priorities.members(w, "homestead")
	var stores := Places.stores(w, defs, Places.area(w, "homestead"))
	var hay_out := -1
	var barley_out := -1
	for day in 12:
		w.time += Clock.DAY
		Livestock.day(w, defs, place, members, stores[0])
		var hay := 0
		var barley := 0
		for s in stores:
			hay += Inventory.count(s.storage, "hay")
			barley += Inventory.count(s.storage, "barley")
		if hay == 0 and hay_out < 0:
			hay_out = day + 1
		if barley == 0 and barley_out < 0:
			barley_out = day + 1
	# The figure is the days of feeding the stores hold; the herd's own food carries it one
	# round further before the last is taken (fed at HUNGRY_BELOW, so a day's slack).
	if absi(hay_out - gd) > 1 or absi(barley_out - hd) > 2:
		return "said %d and %d days; the hay ran out on day %d, the barley on day %d" % [gd, hd, hay_out, barley_out]
	return ""


## The board's short is what sends villagers to cut hay (Livestock.fodder_jobs), in autumn,
## with nothing in the cutter's pack.
func the_boards_short_is_the_fodder_jobs_short() -> String:
	var w := _world("autumn", 2)
	_herd(w, "brackenford", {"goat": 4, "sheep": 2})
	_stock(w, "brackenford", {"hay": 11})
	var someone = Priorities.members(w, "brackenford")[0]
	for item in FEED:
		var n := Inventory.count(someone.inventory, item)
		if n > 0:
			Inventory.take(someone.inventory, item, n)
			w.ledger_change(item, -n)
	var area := Places.area(w, "brackenford")
	var jobs := Livestock.fodder_jobs(w, defs, someone, area, Places.store(w, defs, someone, area)).filter(func(j): return String(j.item) == "hay")
	var p := _pool(w, "brackenford", "hay")
	if jobs.is_empty() or int(jobs[0].short) != int(p.short) or p.kinds != ["goat", "sheep"]:
		return "fodder job %s, board %s" % [jobs, p]
	var t := _texts(Chores.rows(w, defs, "brackenford"))
	return "" if ("goats and sheep want about %d hay or oats (have 11: bring in %d more)" % [int(p.want), int(p.short)]) in t else t


func the_board_shows_it_late_summer_to_winter() -> String:
	var w := _world("summer", 3)
	_herd(w, "homestead", {"goat": 3, "hen": 4})
	_stock(w, "homestead", {"hay": 10})
	var t := _texts(Chores.rows(w, defs, "homestead"))
	if not "head The animals' feed" in t or "For winter" in t:
		return "early summer: the feed, no winter line yet:\n%s" % t
	if not "the 3 goats and 4 hens are grazing" in t and not "the 3 goats are grazing" in t:
		return "grazing words:\n%s" % t
	for at in [["summer", 9], ["autumn", 1], ["winter", 14]]:
		_at(w, at[0], at[1])
		t = _texts(Chores.rows(w, defs, "homestead"))
		if not "For " in t or not "goats want about" in t:
			return "%s day %d: the winter line:\n%s" % [at[0], at[1], t]
	_at(w, "spring", 2)
	t = _texts(Chores.rows(w, defs, "homestead"))
	if "For winter" in t:
		return "spring: no winter line on the board:\n%s" % t
	return "" if String(FeedWords.winter(w, defs, "homestead", true)[0]).begins_with("For winter: goats want") else "the season card's form: always"


func the_cat_finds_its_own() -> String:
	var w := _world("winter", 2)
	_herd(w, "homestead", {"goat": 1, "cat": 1})
	_stock(w, "homestead", {"hay": 5})
	var fp := Livestock.feed_pools(w, defs, "homestead")
	if fp.finds_own != ["cat"] or fp.pools.size() != 1:
		return "%s" % [fp]
	var d: String = FeedWords.days(w, defs, "homestead")[0]
	if d != "about 5 days of hay or oats for the goat; the cat finds its own":
		return d
	_herd(w, "homestead", {"cat": 1})
	if String(FeedWords.days(w, defs, "homestead")[0]) != "" or String(FeedWords.winter(w, defs, "homestead", true)[0]) != "":
		return "a cat alone: no feed lines"
	# 0.54.2: nor do villagers go out in autumn for a cat's winter fodder
	var wa := _world("autumn", 5)
	_herd(wa, "homestead", {"cat": 1})
	var keeper = null
	for o in Places.members(wa, "homestead"):
		if o.id != wa.pc:
			keeper = o
	if keeper == null:
		keeper = wa.pc_entity()
	var jobs: Array = Livestock.fodder_jobs(wa, defs, keeper, Places.area(wa, "homestead"), null)
	return "" if jobs.is_empty() else "a cat wants no winter fodder: %s" % [jobs]


## 0.70: oats feed goats and hens alike. The two stay apart (the goats' figure never counts the
## hens' barley), and the oats are counted once: the goats take what their want leaves short,
## the hens what is left.
func a_feed_both_eat_is_counted_once() -> String:
	var w := _world("autumn", 1)
	_herd(w, "homestead", {"goat": 3, "hen": 4})
	_stock(w, "homestead", {"barley": 100})
	var g := _pool(w, "homestead", "hay")
	var h := _pool(w, "homestead", "barley")
	if g == h or g.kinds != ["goat"] or h.kinds != ["hen"] or not g.items.has("oats") or not h.items.has("oats"):
		return "two pools, both with oats: %s" % [Livestock.feed_pools(w, defs, "homestead")]
	if int(g.have) != 0 or int(g.short) != 3 * sd:
		return "barley is no goat's feed: %s" % [g]
	_stock(w, "homestead", {"hay": 40, "oats": 10})
	g = _pool(w, "homestead", "hay")
	h = _pool(w, "homestead", "barley")
	var want_h := ceili(4 * 0.5 * sd)
	if int(g.have) != 45 or int(g.short) != 0 or int(h.have) != 5 or int(h.short) != want_h - 5:
		return "40 hay and 10 oats: goats %s, hens %s" % [g, h]
	var line: String = FeedWords.winter(w, defs, "homestead")[0]
	var said := "For winter: goats want about 45 hay or oats (have 45: enough); hens about %d barley, seed, or oats (have 5: bring in %d more)." % [want_h, want_h - 5]
	return "" if line == said else line


# --- --show -----------------------------------------------------------------------------------

## A fresh world lived by the day step (as a skip lives it) through its first year, the lines
## for the homestead and Brackenford at a few days.
func _show() -> void:
	var w := World.new()
	w.found(defs, int(_arg("--seed", "7")), "2026-01-01T00:00:00Z")
	w._defs = defs
	var Skip = load("res://sim/systems/skip.gd")
	Skip.begin(w, defs)
	for at in [["spring", 1], ["summer", 10], ["autumn", 3], ["autumn", 14], ["winter", 5], ["winter", 13]]:
		var to: int = defs.config.calendar.seasons.find(at[0]) * sd + int(at[1]) - 1
		if to > Clock.day(w.time):
			Skip.run(w, defs, to - Clock.day(w.time))
		for place in ["homestead", "brackenford"]:
			var herd := {}
			for a in Livestock.owned(w, place):
				herd[a.animal] = int(herd.get(a.animal, 0)) + 1
			print("SHOW %s day %d, %s (herd %s, people %d):" % [at[0], at[1], place, herd, Priorities.members(w, place).size()])
			for r in Chores.rows(w, defs, place).filter(func(r): return String(r[1]).contains("At home:") or String(r[1]).begins_with("For ") or String(r[1]).contains("for the winter")):
				print("  board: %s" % r[1])
			print("  card:  %s" % FeedWords.winter(w, defs, place, true)[0])


func _arg(name: String, dflt: String) -> String:
	var a := OS.get_cmdline_user_args()
	return a[a.find(name) + 1] if a.find(name) >= 0 and a.find(name) + 1 < a.size() else dflt
