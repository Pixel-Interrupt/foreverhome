extends SceneTree
## 0.60: skill in the gathering (CLAUDE.md "0.60: skill in the gathering"; Work.skill_mult,
## Work.curve_at, data/config/world.json skills.curves). A gathering's round follows a logistic
## curve of the gatherer's raw level (a beginner gets well under half, a master three times and
## more), the same in every tier: the bubble's round (Work._complete), the hourly tier, the day
## step and tier 3 (Chronicle._work, whose land supply now counts rounds); crafts, the harvest
## and the animals keep the old line; villagers rank their foods by their own hand; the Skills
## card's inverse; a snarer's pelt comes only with skill (a `by_level` find).
## tests/test_yield060.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_yield060.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Land := preload("res://sim/systems/land.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-28T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_curves_numbers", "the_curves_shape", "what_keeps_the_old_line", "the_cards_inverse", "beginners_learn_quickly",
			"the_bubbles_round", "the_hourly_tier", "the_day_step_counts_rounds", "a_want_in_items_is_met",
			"foods_ranked_by_the_hand", "the_pelt_comes_with_skill", "villagers_get_pelts", "the_ledger_holds", "a_sheep_is_worth_keeping"]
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


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _p(pid: String) -> Dictionary:
	return defs.get_def("processes", pid)


## A round's items at `level`, before the land and the knife.
func _round(pid: String, level: float) -> float:
	return float(_p(pid).outputs[0].qty) * Work.skill_mult(defs, _p(pid), level)


# --- the curve ----------------------------------------------------------------------------------

## The player's numbers: a berry round about 2-3 at skill 1 (not 6), about 20 at 100; the table the
## decision record gives (CLAUDE.md), so a change to the data shows here.
func the_curves_numbers() -> String:
	var b1 := _round("forage_berries", 1.0)
	var b100 := _round("forage_berries", 100.0)
	if b1 < 2.0 or b1 > 3.2:
		return "berries at 1: %.2f (want about 2-3)" % b1
	if b100 < 19.0 or b100 > 21.0:
		return "berries at 100: %.2f (want about 20)" % b100
	var want := {   # process: [1, 10, 20, 50, 100]
		"forage_berries": [3.09, 4.27, 6.58, 16.84, 20.4],
		"dig_roots": [1.55, 2.13, 3.29, 8.42, 10.2],
		"catch_fish": [1.55, 2.13, 3.29, 8.42, 10.2],
		"hunt_small_game": [1.03, 1.42, 2.19, 5.61, 6.8],
		"cut_poles": [1.67, 2.03, 2.74, 4.73, 5.0],   # (1.6, skills_split: Forestry's own curve, a little more at the foot)
	}
	var lv := [1.0, 10.0, 20.0, 50.0, 100.0]
	for pid in want:
		for i in lv.size():
			var got := _round(pid, lv[i])
			if absf(got - float(want[pid][i])) > 0.06:
				return "%s at %d: %.2f, the record says %.2f" % [pid, int(lv[i]), got, float(want[pid][i])]
	# the old line where it's still read: 6 berries x (0.75 + 0.025 x 20) at 20 would be 7.5
	if _round("forage_berries", 20.0) >= 7.5:
		return "a forager of 20 should get less than the old 7.5"
	return ""


## Rising, continuous (no step between tenths of a level bigger than the steepest slope allows),
## steepest through the middle and flat toward the top, for every curve in the data.
func the_curves_shape() -> String:
	var curves: Dictionary = defs.config.skills.get("curves", {})
	if curves.size() < 4:
		return "curves for foraging, hunting, construction and smithing: %s" % str(curves.keys())
	for sk in curves:
		var c: Dictionary = curves[sk]
		var last := Work.curve_at(defs, c, 0.0)
		if absf(last - float(c.least)) > 1e-6 or absf(Work.curve_at(defs, c, 100.0) - float(c.most)) > 1e-6:
			return "%s: least at 0 and most at 100" % sk
		var top_step := 0.0
		for i in range(1, 1001):
			var v := Work.curve_at(defs, c, i / 10.0)
			if v < last - 1e-12:
				return "%s falls at %.1f" % [sk, i / 10.0]
			top_step = maxf(top_step, v - last)
			last = v
		var slope := func(at: float) -> float: return Work.curve_at(defs, c, at + 1.0) - Work.curve_at(defs, c, at)
		if top_step > 0.05:
			return "%s jumps %.3f in a tenth of a level" % [sk, top_step]
		if not (slope.call(float(c.mid)) > slope.call(3.0) * 2.0 and slope.call(float(c.mid)) > slope.call(85.0) * 5.0):
			return "%s should be steep in the middle (%.3f) and flat at the ends (%.3f, %.3f)" % [sk, slope.call(float(c.mid)), slope.call(3.0), slope.call(85.0)]
	return ""


## Crafts, the harvest and the animals' products, and gatherings of a skill with no curve, keep
## yield_at_zero + effective level x yield_per_level.
func what_keeps_the_old_line() -> String:
	var cfg: Dictionary = defs.config.skills
	for lv in [0.0, 5.0, 20.0, 60.0]:
		var old: float = cfg.yield_at_zero + Work.effective_level(defs, lv) * cfg.yield_per_level
		for pid in ["cook_fish", "cut_hay", "gather_woundwort", "harvest"]:
			if not defs.has("processes", pid):
				continue
			if absf(Work.skill_mult(defs, _p(pid), lv) - old) > 1e-9:
				return "%s at %d: %.3f, the old line %.3f" % [pid, int(lv), Work.skill_mult(defs, _p(pid), lv), old]
			if not Work.curve_of(defs, _p(pid)).is_empty():
				return "%s has a curve" % pid
	for pid in ["forage_berries", "forage_mushrooms", "dig_roots", "hunt_small_game", "catch_fish", "chop_firewood", "cut_poles", "cut_thatch", "quarry_stone", "pick_rubble", "mine_ore", "fell_timber"]:
		if Work.curve_of(defs, _p(pid)).is_empty():
			return "%s should follow a curve" % pid
	if not Work.curve_of(defs, _p("draw_water")).is_empty():
		return "water has no skill and no curve"
	return ""


## The Skills card's "the next whole item at level N": curve_level_for undoes curve_at.
func the_cards_inverse() -> String:
	for sk in defs.config.skills.curves:
		var c: Dictionary = defs.config.skills.curves[sk]
		for lv in [0.5, 3.0, 17.0, 30.0, 55.0, 90.0]:
			var back := Work.curve_level_for(defs, c, Work.curve_at(defs, c, lv))
			if absf(back - lv) > 1e-3:
				return "%s: level %.1f -> %.3f -> %.3f" % [sk, lv, Work.curve_at(defs, c, lv), back]
		if Work.curve_level_for(defs, c, float(c.most) + 0.1) != INF:
			return "%s: past the top is never reached" % sk
	return ""


## The foraging and hunting curves' first levels come quickly (x4 at nothing, fading by ten
## levels) and the high ones slowly (about a third at 30, a tenth at 60); smithing, construction and every
## skill without a curve's learning learn as before.
func beginners_learn_quickly() -> String:
	var c: Dictionary = defs.config.skills.curves.foraging
	var g := func(lv: float) -> float:
		return (1.0 + float(c.learn_boost) * exp(-lv / float(c.learn_fade))) / (1.0 + pow(lv / float(c.learn_slow), 2.0))
	for lv in [0.0, 5.0, 12.0, 30.0, 60.0, 95.0]:
		if absf(Work.beginners_mult(defs, "foraging", lv) - g.call(lv)) > 1e-9:
			return "foraging's pace at %d: %.4f, want %.4f" % [int(lv), Work.beginners_mult(defs, "foraging", lv), g.call(lv)]
	if Work.beginners_mult(defs, "foraging", 0.0) < 2.5 or Work.beginners_mult(defs, "foraging", 60.0) > 0.2:
		return "quick at first (%.2f), slow by 60 (%.2f)" % [Work.beginners_mult(defs, "foraging", 0.0), Work.beginners_mult(defs, "foraging", 60.0)]
	var at0: float = g.call(0.0)
	var last := 99.0
	for lv in range(0, 101):
		var gl := Work.beginners_mult(defs, "hunting", float(lv))
		if gl > last + 1e-12:
			return "learning should only slow as the level rises (%d)" % lv
		last = gl
	for sk in ["magic", "farming"]:
		if Work.beginners_mult(defs, sk, 0.0) != 1.0:
			return "%s learns as before" % sk
	# 0.60 (playtest: "yes slow crafting and building too"): crafting (no yield curve: its pace in
	# skills.learning) and construction learn on the gatherers' pace; smithing too (the designer's ask:
	# as crafting and building), its learn_* keys on its yield curve.
	for sk in ["crafting", "construction", "smithing"]:
		for lv in [0.0, 20.0, 60.0]:
			if absf(Work.beginners_mult(defs, sk, lv) - g.call(lv)) > 1e-9:
				return "%s's pace at %d: %.4f, want %.4f" % [sk, int(lv), Work.beginners_mult(defs, sk, lv), g.call(lv)]
	var w := _world(7)
	var e = _who(w, "Hale")
	e.skills["foraging"] = 0.0
	Work.grow_skill(defs, e, "foraging", 1.0)
	var got := float(e.skills.foraging)
	var plain: float = defs.config.skills.xp_per_hour * Work.Body.Peoples.aptitude(defs, e, "foraging") * Work.Leanings.mult(e, "foraging") * load("res://sim/systems/needs.gd").thriving_mult(defs, e)   # (0.88 changed it: thriving learns faster)
	if absf(got - plain * at0) > 1e-6:
		return "an hour's foraging from nothing: %.4f, want %.4f" % [got, plain * at0]
	return ""


# --- every tier -----------------------------------------------------------------------------

## A bubble round at a berry spot (Work._complete, untouched ground): a beginner's and a master's
## over many rounds average what the curve says.
func the_bubbles_round() -> String:
	for lv in [1.0, 80.0]:
		var w := _world(7)
		var pc = w.pc_entity()
		w.time = Clock.DAY * int(defs.config.calendar.season_days) + 10 * Clock.HOUR   # summer
		pc.skills["foraging"] = lv
		var spot := AI._nearest_tag_spot(w, defs, pc.pos, "berries", "forage_berries")
		if spot.x < 0:
			return "no berries near the player"
		var sum := 0
		var want := 0.0
		for i in 80:
			for st in pc.inventory:   # (cleared through the ledger)
				w.ledger_change(st.item, -int(st.qty))
			pc.inventory = []
			pc.pos = spot
			pc.skills["foraging"] = lv   # (the round's practice put back: the level measured stays)
			w.depleted.erase("forage_berries")
			w.entities[w.homestead].ai.erase("land")   # untouched ground each round
			want += _round("forage_berries", lv) * Land.mult_at(w, defs, "forage_berries", spot)
			Work._complete(w, defs, pc, "forage_berries", spot)
			sum += Inventory.count(pc.inventory, "berries")
		if absf(sum - want) > maxf(12.0, want * 0.06):
			return "80 rounds at %d brought %d berries; the curve and the ground say %.0f" % [int(lv), sum, want]
		var bad := Invariants.check(w, defs)
		if not bad.is_empty():
			return "invariants: %s" % bad[0]
	return ""


## The hourly tier works the same rounds (Tiers._work_hour -> Work._complete): a master fisher's
## hours bring in several times a beginner's.
func the_hourly_tier() -> String:
	var got := {}
	for lv in [2.0, 70.0]:
		var w := _world(7)
		w.time = Clock.DAY * int(defs.config.calendar.season_days) + 9 * Clock.HOUR
		var e = _who(w, "Hale")
		e.skills["fishing"] = lv   # (1.6: fishing has a skill of its own)
		e.inventory = []
		var spot := AI._nearest_tag_spot(w, defs, e.pos, "water", "catch_fish")
		if spot.x < 0:
			return "no water near Hale"
		for h in 9:
			w.depleted.erase("catch_fish")
			Tiers._work_hour(w, defs, e, "catch_fish", spot)
		got[lv] = Inventory.count(e.inventory, "raw_fish")
	var ratio := float(got[70.0]) / maxf(1.0, float(got[2.0]))
	var want := Work.skill_mult(defs, _p("catch_fish"), 70.0) / Work.skill_mult(defs, _p("catch_fish"), 2.0)
	if got[2.0] <= 0 or ratio < want * 0.6:
		return "fish in nine hours: %d at 2, %d at 70 (x%.1f; the curve x%.1f)" % [got[2.0], got[70.0], ratio, want]
	return ""


## The day step: the land's supply is taken a round's share a round (`#pid`), whatever the round
## yields: a master forager and a beginner exhaust a square of bushes in the same rounds, and the
## master brings home the more.
func the_day_step_counts_rounds() -> String:
	var res := {}
	for lv in [1.0, 90.0]:
		var w := _world(7)
		w.time = Clock.DAY * int(defs.config.calendar.season_days) + 8 * Clock.HOUR
		var e = _who(w, "Hale")
		e.skills["foraging"] = lv
		var place = null
		for p in w.map.places:
			if String(p.id) == Places.home_id(w, e):
				place = p
		var supply: Dictionary = Chronicle._supply_for(w, defs, place)
		var full := int(supply.get("forage_berries", 0))
		if full < 30:   # (1.1: the homestead's gathering reach holds ~31 a day, not SUPPLY_RADIUS's)
			return "the homestead's berries: %d a day" % full
		var taken := {"#forage_berries": full - 30}   # five rounds of six left today
		e.inventory = []
		var hours := Chronicle._work(w, defs, e, "forage_berries", 40.0, e.inventory, 99, supply, taken, Rect2i())
		res[lv] = [snappedf(hours, 0.01), Inventory.count(e.inventory, "berries"), int(taken.get("#forage_berries", 0)) - (full - 30)]
	if int(res[1.0][2]) != 30 or int(res[90.0][2]) != 30:
		return "the land's share taken: %s at 1, %s at 90 (want 30 each: five rounds)" % [str(res[1.0]), str(res[90.0])]
	if int(res[90.0][1]) < int(res[1.0][1]) * 4:
		return "a master's berries from the same land: %d against a beginner's %d" % [res[90.0][1], res[1.0][1]]
	return ""


## A want in items (a plan's poles, the room for berries that won't keep) is met by what a round
## gives in their hands: a master gathers fewer rounds for it, a beginner more.
func a_want_in_items_is_met() -> String:
	var rounds := {}
	for lv in [1.0, 90.0]:
		var w := _world(7)
		w.time = Clock.DAY * int(defs.config.calendar.season_days) + 8 * Clock.HOUR
		var e = _who(w, "Hale")
		e.skills["foraging"] = lv
		e.inventory = []
		var taken := {}
		# (1.1: 15, not 24: the homestead's gathering reach bears about six rounds a day, and a
		# beginner's round is about three)
		Chronicle._work(w, defs, e, "forage_berries", 40.0, e.inventory, 99, {}, taken, Rect2i(), 15)
		var n := Inventory.count(e.inventory, "berries")
		if n < 12 or n > 15 + 2 * _round("forage_berries", lv) + 2:
			return "15 berries wanted at %d: got %d" % [int(lv), n]
		rounds[lv] = int(taken.get("#forage_berries", 0)) / 6
	if int(rounds[90.0]) >= int(rounds[1.0]):
		return "rounds for 15 berries: %d at 1, %d at 90" % [rounds[1.0], rounds[90.0]]
	return ""


## A good hunter and a poor forager puts game and fish first (the day step's ranking, the bubble's
## and the hourly tier's choice read Work.yield_mult the same way).
func foods_ranked_by_the_hand() -> String:
	var w := _world(7)
	w.time = Clock.DAY * int(defs.config.calendar.season_days) + 8 * Clock.HOUR
	var e = _who(w, "Hale")
	var foods := ["forage_berries", "dig_roots", "catch_fish", "hunt_small_game"]
	e.skills["foraging"] = 1.0
	e.skills["hunting"] = 90.0
	var hid := Places.home_id(w, e)
	var a: Array = Chronicle.rank_by_land(w, defs, hid, foods, e)
	if not String(a[0]) in ["catch_fish", "hunt_small_game"]:
		return "a hunter of 90 ranked %s" % str(a)
	e.skills["foraging"] = 90.0
	e.skills["hunting"] = 1.0
	var b: Array = Chronicle.rank_by_land(w, defs, hid, foods, e)
	if String(b[0]) in ["catch_fish", "hunt_small_game"]:
		return "a forager of 90 ranked %s" % str(b)
	if AI.best_hand(defs, e, foods) < Work.skill_mult(defs, _p("forage_berries"), 90.0) - 1e-9:
		return "best_hand is the most any of them gives"
	return ""


# --- pelts ------------------------------------------------------------------------------------

func _pelt(lv: float) -> float:
	var d := _p("hunt_small_game")
	for f in d.finds:
		if String(f.item) == "rabbit_pelt":
			return Work.find_chance(defs, {"skills": {"hunting": lv}}, d, f)
	return -1.0


## None to speak of at low skill, about a sixth at 60, about 45% at 100; rising all the way.
func the_pelt_comes_with_skill() -> String:
	if _pelt(1.0) < 0.0:
		return "hunt_small_game has no rabbit_pelt find"
	# 1.6 (hides_about; the designer: an ordinary hunter brings home a pelt now and then, and villages never had a hide)
	if _pelt(1.0) > 0.01 or _pelt(20.0) > 0.15 or _pelt(20.0) < 0.05 or _pelt(40.0) > 0.35:
		return "too likely low down: %.4f at 1, %.4f at 20, %.4f at 40" % [_pelt(1.0), _pelt(20.0), _pelt(40.0)]
	if _pelt(60.0) < 0.35 or _pelt(60.0) > 0.44 or _pelt(100.0) < 0.4 or _pelt(100.0) > 0.5:
		return "%.3f at 60, %.3f at 100" % [_pelt(60.0), _pelt(100.0)]
	var last := 0.0
	for i in 101:
		if _pelt(float(i)) < last - 1e-12:
			return "falls at %d" % i
		last = _pelt(float(i))
	return ""


## The day step's snaring (finds_abstract) and the bubble's give pelts by the same chance: a
## master's 400 rounds bring about 180, a beginner's a handful (1.6; none before).
func villagers_get_pelts() -> String:
	var w := _world(7)
	w.time = Clock.DAY * int(defs.config.calendar.season_days) + 8 * Clock.HOUR
	var e = _who(w, "Hale")
	var into := []
	e.skills["hunting"] = 100.0
	Work.finds_abstract(w, defs, e, _p("hunt_small_game"), 400, into)
	var hi := Inventory.count(into, "rabbit_pelt")
	into = []
	e.skills["hunting"] = 5.0
	Work.finds_abstract(w, defs, e, _p("hunt_small_game"), 400, into)
	var lo := Inventory.count(into, "rabbit_pelt")
	if hi < 160 or hi > 200 or lo > 15:   # (1.6: six or so at 5)
		return "pelts in 400 rounds: %d at 100 (want ~180), %d at 5" % [hi, lo]
	var pc = w.pc_entity()
	pc.skills["hunting"] = 100.0
	var spot := AI._nearest_tag_spot(w, defs, pc.pos, "forest", "hunt_small_game")
	var n := 0
	for i in 200:
		pc.inventory = []
		pc.pos = spot
		w.depleted.erase("hunt_small_game")
		Work._complete(w, defs, pc, "hunt_small_game", spot)
		n += Inventory.count(pc.inventory, "rabbit_pelt")
	if n < 70 or n > 110:
		return "the bubble's 200 rounds at 100 brought %d pelts (want ~90)" % n
	return ""


## A fresh world skipped a season with the curve: the ledger and the invariants hold, and
## nobody of the homestead's three starves in it.
func the_ledger_holds() -> String:
	var w := _world(5)
	w.checks = false
	var Skip = load("res://sim/systems/skip.gd")
	Skip.begin(w, defs)
	Skip.run(w, defs, 30)
	var bad := Invariants.check(w, defs)
	if not bad.is_empty():
		return "invariants: %s" % bad[0]
	for o in w.obituaries:
		if String(o.get("cause", "")) == "food":
			return "someone starved in the first month: %s" % str(o)
	return ""


## 0.60 (playtest: "sheep should be pricier"): a yearly fleece counted once left a sheep worth a
## tenth of a goat (24 against 181.5, by base worth). Its stock worth puts it at a goat's.
func a_sheep_is_worth_keeping() -> String:
	var sheep: float = Trade.animal_worth(null, defs, null, "sheep")
	var goat: float = Trade.animal_worth(null, defs, null, "goat")
	# 0.60 (the designer: a sheep worth the same as a goat): stock_worth 158, 181.9 against 181.5
	if absf(sheep - goat) > 0.1 * goat:
		return "a sheep %.1f against a goat %.1f: want within 10%%" % [sheep, goat]
	return ""
