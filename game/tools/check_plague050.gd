extends SceneTree
## 0.50: the pressure of plenty (systems/contagion.gd, systems/vermin.gd, systems/blight.gd).
## Sickness passes along real contact (a roof, a home, a meeting, a friend; not across the map),
## kept apart and treated it passes on less, winter is worse, the crowded get first cases more,
## the recovered resist, a lone healer is swamped, the frail sink faster; mice grow with the
## hoard and a granary or a cat keeps them down; a stray cat comes and is taken in; blight takes
## a field of one crop among its like more than a mix, spreads, is pulled by tending; it all
## round-trips a save; and (slow) an outbreak in a far village, a skip, a century.
## tests/test_plague050.py runs it.
##   godot --headless --path game --script res://tools/check_plague050.gd -- [--only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Contagion := preload("res://sim/systems/contagion.gd")
const Vermin := preload("res://sim/systems/vermin.gd")
const Blight := preload("res://sim/systems/blight.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const EXPORT := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["sickness_goes_along_contact", "apart_and_treated_pass_on_less", "winter_is_worse_than_summer",
			"the_crowded_get_first_cases_more", "the_recovered_resist_a_while", "a_lone_healer_is_swamped",
			"the_frail_sink_faster", "a_household_keeps_its_sick_apart", "the_player_keeps_apart_and_away",
			"mice_grow_with_the_hoard", "a_stray_cat_comes_and_is_taken_in", "blight_takes_one_crop_more_than_a_mix",
			"tending_pulls_blight_and_rotation_turns", "it_all_round_trips_a_save",
			"an_outbreak_in_a_far_village", "a_skip_of_plenty_bites_but_goes_on"]:
		if only.has("--only") and not name in only:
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
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _people(w: World) -> Array:
	return w.living_people().filter(func(e): return e.kind == "person" and e.alive)


func _ex(w: World, id: String) -> Dictionary:
	var people := _people(w)
	return Contagion.exposure(w, defs, people, id, Contagion.context(w, defs, people))


func _at(ex: Dictionary, e) -> float:
	return float(ex.get(e.id, [0.0])[0])


## The season's day: the first day of `season` this year.
func _to_season(w: World, season: String) -> void:
	var cal: Dictionary = defs.config.calendar
	var i: int = (cal.seasons as Array).find(season)
	w.time = (Clock.day(w.time) / Clock.year_days(cal)) * Clock.year_seconds(cal) + i * int(cal.season_days) * Clock.DAY + 12 * Clock.HOUR


# --- sickness -------------------------------------------------------------------------------

func sickness_goes_along_contact() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	Disease.fall_ill(w, defs, hale, "cough")
	var ex := _ex(w, "cough")
	print("  Hale coughing: Tamsin (his home) %.2f, Orrin (Brackenford) %.2f" % [_at(ex, tamsin), _at(ex, orrin)])
	if _at(ex, tamsin) <= 0.0:
		return "a housemate should be exposed"
	if _at(ex, orrin) > 0.0:
		return "someone in another village who hasn't met him shouldn't be"
	w.record("chatted", [hale.id, orrin.id], {})
	ex = _ex(w, "cough")
	print("  after a chat with Orrin: Orrin %.2f, Bree %.2f" % [_at(ex, orrin), _at(ex, bree)])
	if _at(ex, orrin) <= 0.0:
		return "a chat today should expose Orrin"
	if _at(ex, bree) > 0.0:
		return "Bree didn't meet him"
	# a friend in another village: calls back and forth
	if Places.home_id(w, orrin) != Places.home_id(w, hale):
		var Social = load("res://sim/systems/social.gd")
		Social.form(w, "friend", hale.id, bree.id, {}, true)
		ex = _ex(w, "cough")
		if _at(ex, bree) <= 0.0:
			return "a friend elsewhere should be a little exposed"
	# and the day's draw: over many days the housemate catches it far more than Brackenford
	var caught := {"t": 0, "o": 0}
	for e in _people(w):
		e.skills["medicine"] = 0.0   # nobody to treat him: he passes it on in full
	var days := 0
	for d in 400:   # (0.54: until her third, was 80 days: at ~0.06 a day her ~5 cases fell to 0 when cloth054's feral flocks moved the draws)
		if caught.t >= 3:
			break
		days += 1
		if not Disease.has(hale, "cough"):
			Disease.fall_ill(w, defs, hale, "cough")
		hale.conditions[0]["stage_since"] = w.time
		hale.conditions[0]["treated"] = false
		w.time += Clock.DAY
		Disease.day(w, defs)
		for k in [["t", tamsin], ["o", orrin]]:
			if Disease.has(k[1], "cough"):
				caught[k[0]] += 1
				k[1].conditions.clear()
				k[1].ai.erase("resist")
	print("  %d days beside a cough: Tamsin caught it %d times, Orrin %d" % [days, caught.t, caught.o])
	return "" if caught.t > caught.o and caught.t >= 3 else "the housemate should catch it far more"


func apart_and_treated_pass_on_less() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	Disease.fall_ill(w, defs, hale, "fever")
	var base := _at(_ex(w, "fever"), tamsin)
	hale.ai["apart"] = 1
	var apart := _at(_ex(w, "fever"), tamsin)
	hale.ai.erase("apart")
	hale.conditions[0]["treated"] = true
	var treated := _at(_ex(w, "fever"), tamsin)
	print("  Tamsin's exposure to Hale's fever: %.2f, kept apart %.2f, treated %.2f" % [base, apart, treated])
	return "" if apart < base and treated < base and apart > 0.0 else "kept apart or treated should pass on less (bonds still carry some)"


func winter_is_worse_than_summer() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	Disease.fall_ill(w, defs, hale, "cough")
	_to_season(w, "summer")
	var summer := _at(_ex(w, "cough"), tamsin)
	_to_season(w, "winter")
	var winter := _at(_ex(w, "cough"), tamsin)
	print("  summer %.2f, winter %.2f" % [summer, winter])
	return "" if winter > summer * 1.25 else "winter indoors should be worse"


func the_crowded_get_first_cases_more() -> String:
	var w := _world()
	var wren = w.pc_entity()
	var people := _people(w)
	var ctx := Contagion.context(w, defs, people)
	var alone: float = float(Contagion.chances(w, defs, wren, "cough", ctx, {}).first)
	# the same person in a crowd: twenty more at home, five under the roof
	var home := Places.home_id(w, wren)
	ctx["home_n"][home] = 22
	ctx["roof"][wren.id] = -7
	ctx["under"][-7] = 6
	var crowded: float = float(Contagion.chances(w, defs, wren, "cough", ctx, {}).first)
	# a trader met today
	ctx["outside"][wren.id] = 2
	var met: float = float(Contagion.chances(w, defs, wren, "cough", ctx, {}).first)
	print("  a first cough a day: %.5f at a small homestead, %.5f crowded under one roof, %.5f after two traders" % [alone, crowded, met])
	if not (crowded > alone * 1.5 and met > crowded):
		return "crowding and meeting travellers should bring first cases on"
	# the flux from beasts kept close
	ctx["animals"][home] = 6
	var beasts: float = float(Contagion.chances(w, defs, wren, "flux", ctx, {}).first)
	ctx["animals"][home] = 0
	var none: float = float(Contagion.chances(w, defs, wren, "flux", ctx, {}).first)
	print("  the flux: %.5f with six beasts, %.5f with none" % [beasts, none])
	return "" if beasts > none else "beasts kept close should bring the flux"


func the_recovered_resist_a_while() -> String:
	var w := _world()
	var tamsin = _who(w, "Tamsin")
	Disease.fall_ill(w, defs, tamsin, "cough")
	tamsin.conditions[0]["treated"] = true
	tamsin.conditions[0]["stage_since"] = w.time - 10 * Clock.DAY
	Disease._advance(w, defs, tamsin)
	if Disease.has(tamsin, "cough"):
		return "a treated cough should end"
	var days := float(defs.get_def("diseases", "cough").resist_days)
	if not Contagion.resisting(w, tamsin, "cough"):
		return "should resist it after"
	w.time += int(days + 1) * Clock.DAY
	return "" if not Contagion.resisting(w, tamsin, "cough") else "the resistance should wear off after %d days" % int(days)


func a_lone_healer_is_swamped() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var home := Places.home_id(w, hale)
	var sick := []
	for e in _people(w):
		if e != hale and Places.home_id(w, e) == home and e.id != w.pc:
			sick.append(e)
	# more of the household than one healer can see to: Brackenford's people moved in
	for e in _people(w):
		if Places.home_id(w, e) == "brackenford" and sick.size() < 5:
			var Social = load("res://sim/systems/social.gd")
			for b in Social.bonds_of(w, e.id, "home"):
				w.bonds.erase(b)
			Social.form(w, "home", e.id, int(w.place_ids[home]), {}, true)
			w.touch_bonds()
			w._home_cache = {}
			sick.append(e)
	for e in sick:
		Disease.fall_ill(w, defs, e, "cough")
	hale.skills["medicine"] = 1.0
	var per_day: int = int(floor(float(defs.config.contagion.care_a_day) + float(defs.config.contagion.care_per_level) * 1.0))
	Disease._care(w, defs, _people(w))
	var treated := sick.filter(func(e): return bool(e.conditions[0].get("treated", false))).size()
	print("  %d sick, one healer of Medicine 1: %d treated today (a day's care %d)" % [sick.size(), treated, per_day])
	return "" if treated == per_day and sick.size() > per_day else "one healer should see to only %d a day" % per_day


func the_frail_sink_faster() -> String:
	var w := _world()
	var a = _who(w, "Tamsin")
	var b = _who(w, "Hale")
	var year: int = Clock.year_seconds(defs.config.calendar)
	a.born = w.time - 30 * year
	b.born = w.time - 80 * year
	var fa := Contagion.frailty(w, defs, a)
	var fb := Contagion.frailty(w, defs, b)
	for e in [a, b]:
		Disease.fall_ill(w, defs, e, "cough")
		e.conditions[0]["stage"] = 2
	var da := Disease.damage_per_hour(defs, a)
	var db := Disease.damage_per_hour(defs, b)
	b.born = w.time - 2 * year
	var fc := Contagion.frailty(w, defs, b)
	print("  frailty at 30: %.2f, at 80: %.2f, at 2: %.2f; a cough on the chest drains %.2f against %.2f an hour" % [fa, fb, fc, da, db])
	return "" if fb > 1.5 * fa and fc > 1.5 * fa and db > da else "the old and the very young should sink faster"


func a_household_keeps_its_sick_apart() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	Disease.fall_ill(w, defs, bree, "cough")
	bree.skills["medicine"] = 0.0
	orrin.skills["medicine"] = 0.0
	Contagion._choices(w, defs, _people(w), Contagion.context(w, defs, _people(w)))
	if Contagion.kept_apart(w, bree):
		return "nobody at Brackenford knows enough medicine to keep her apart"
	orrin.skills["medicine"] = float(defs.config.contagion.apart_medicine)
	Contagion._choices(w, defs, _people(w), Contagion.context(w, defs, _people(w)))
	if not Contagion.kept_apart(w, bree):
		return "a healer at home should keep her apart"
	bree.conditions.clear()
	Contagion._choices(w, defs, _people(w), Contagion.context(w, defs, _people(w)))
	return "" if not Contagion.kept_apart(w, bree) else "well again, she should come back"


func the_player_keeps_apart_and_away() -> String:
	var w := _world()
	var wren = w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	if Commands.apply(w, defs, {"type": "keep_apart"}) == "":
		return "Wren isn't sick: nothing to keep apart"
	Disease.fall_ill(w, defs, wren, "cough")
	var why := Commands.apply(w, defs, {"type": "keep_apart"})
	if why != "" or not Contagion.kept_apart(w, wren):
		return "Wren should be able to keep herself apart: %s" % why
	wren.conditions.clear()
	Disease.fall_ill(w, defs, tamsin, "cough")
	var before := _at(_ex(w, "cough"), wren)
	why = Commands.apply(w, defs, {"type": "keep_away", "days": 3})
	var after := _at(_ex(w, "cough"), wren)
	print("  Wren's exposure to Tamsin's cough: %.2f, keeping away %.2f" % [before, after])
	if why != "" or not (after < before):
		return "keeping away should cut Wren's exposure (%s)" % why
	Contagion._choices(w, defs, _people(w), Contagion.context(w, defs, _people(w)))
	if wren.moodlets.filter(func(m): return m.why == "keeping away from the sick").is_empty():
		return "keeping away should weigh on her"
	tamsin.pos = wren.pos + Vector2i(1, 0)
	tamsin.ai.erase("apart")   # (her household may have kept her apart already: a healer at home)
	why = Commands.apply(w, defs, {"type": "keep_apart", "of": tamsin.id})
	return "" if why == "" and Contagion.kept_apart(w, tamsin) else "Wren should be able to keep her housemate apart: %s" % why


# --- stores ---------------------------------------------------------------------------------

func _store_with(w: World, type: String, at: Vector2i, item: String, qty: int) -> Dictionary:
	var s: Dictionary = w.add_structure(defs, type, at)
	Inventory.add(s.storage, item, qty)
	w.ledger_change(item, qty)
	return s


func mice_grow_with_the_hoard() -> String:
	var w := _world()
	var spots := [Vector2i(20, 20), Vector2i(26, 20), Vector2i(32, 20), Vector2i(38, 20)]
	var small := _store_with(w, "hut", spots[0], "dried_berries", 20)
	var big := _store_with(w, "hut", spots[1], "dried_berries", 600)
	var granary := _store_with(w, "granary", spots[2], "barley", 600)
	var start_big: int = Inventory.count(big.storage, "dried_berries")
	for d in 40:
		w.time += Clock.DAY
		Vermin.day(w, defs)
	var lost_big: int = start_big - Inventory.count(big.storage, "dried_berries")
	var lost_small: int = 20 - Inventory.count(small.storage, "dried_berries")
	var lost_granary: int = 600 - Inventory.count(granary.storage, "barley")
	print("  40 days: small hut store mice %d (lost %d of 20), big hut store %d (lost %d of %d), granary %d (lost %d of 600)" % [
			int(small.get("mice", 0)), lost_small, int(big.get("mice", 0)), lost_big, start_big, int(granary.get("mice", 0)), lost_granary])
	if not (int(big.get("mice", 0)) > 2 * int(small.get("mice", 0)) and lost_big > 0):
		return "a big hoard should draw far more mice and lose food"
	if not (lost_granary < lost_big):
		return "a granary should lose less than a hut's store"
	var problems := Invariants.check(w, defs)
	return "" if problems.is_empty() else "the ledger: %s" % str(problems).left(200)


func a_stray_cat_comes_and_is_taken_in() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	var store = Places.stores(w, defs, area)[0]
	Inventory.add(store.storage, "dried_berries", 800)
	w.ledger_change("dried_berries", 800)
	store["mice"] = 900
	var came = null
	for d in 200:
		w.time += Clock.DAY
		Vermin.day(w, defs)
		# 0.54: the store kept thick with mice till a cat comes (a ~5% day's draw at 900, falling as the
		# mice eat the berries down: on word it came on day 3, with 0.54's draws on day 120, mice at 6)
		store["mice"] = maxi(int(store.get("mice", 0)), 900)
		for id in w.entity_ids():
			var a = w.entities[id]
			if a.kind == "animal" and a.animal == "cat" and String(a.ai.get("stray_at", "")) == "brackenford":
				came = a
		if came != null:
			break
	if came == null:
		return "no stray cat came to a store full of mice in 200 days"
	print("  a stray cat came to Brackenford on day %d" % Clock.day(w.time))
	if not Livestock.keeperless(w, defs, came):
		return "the stray should be nobody's"
	orrin.skills["animal_handling"] = 6.0
	orrin.tier = 2
	var taken := false
	for d in 8:
		Livestock.claim_strays(w, defs, false)
		if int(came.owner) == int(w.place_ids["brackenford"]):
			taken = true
			break
	if not taken:
		return "Brackenford's handler should take the stray in"
	var before := int(store.get("mice", 0))
	for d in 30:
		w.time += Clock.DAY
		Vermin.day(w, defs)
	print("  taken in: the mice in the store %d -> %d in 30 days (cats x%.2f)" % [before, int(store.get("mice", 0)), Vermin.cats_mult(w, defs, "brackenford")])
	return "" if Vermin.cats_mult(w, defs, "brackenford") < 1.0 and int(store.get("mice", 0)) < before else "a cat at home should keep the mice down"


# --- fields ---------------------------------------------------------------------------------

func _fields(w: World, crops: Array, at: Vector2i) -> Array:
	var out := []
	for i in crops.size():
		var f: Dictionary = w.add_structure(defs, "field", at + Vector2i((i % 4) * 4, (i / 4) * 4))
		f["crop"] = {"id": crops[i], "sown": w.time, "progress": 1.0, "tended": w.time, "neglect": 0, "failed": ""}
		out.append(f)
	return out


func _blight_runs(crops: Array, seed: int) -> int:
	var w := _world(seed)
	var fields := _fields(w, crops, Vector2i(30, 200))
	defs.config.blight["spark_per_day"] = 0.03
	var n := 0
	for d in 12:
		Blight.day(w, defs)
		for f in fields:
			f.crop["progress"] = 1.0   # held growing
			f.crop["tended"] = w.time
	for f in fields:
		if int(f.crop.get("blight", 0)) > 0 or String(f.crop.get("failed", "")) == "blight":
			n += 1
	return n


func blight_takes_one_crop_more_than_a_mix() -> String:
	var keep: float = float(defs.config.blight.spark_per_day)
	var mono := 0
	var mixed := 0
	for s in 6:
		mono += _blight_runs(["barley", "barley", "barley", "barley", "barley", "barley", "barley", "barley"], 100 + s)
		mixed += _blight_runs(["barley", "turnip", "barley", "turnip", "turnip", "barley", "turnip", "barley"], 100 + s)
	defs.config.blight["spark_per_day"] = keep
	print("  six runs of twelve days, eight fields: all barley %d blighted, barley and turnips mixed %d" % [mono, mixed])
	return "" if mono > mixed and mono >= 4 else "a field among its like should be blighted far more"


func tending_pulls_blight_and_rotation_turns() -> String:
	var w := _world()
	var f: Dictionary = _fields(w, ["barley"], Vector2i(30, 200))[0]
	f.crop["blight"] = 300
	Blight.tended(w, f.crop)
	if int(f.crop.get("blight", 0)) != 300 - int(defs.config.blight.tend):
		return "a tending should pull %d" % int(defs.config.blight.tend)
	if not Farming.tending_due(w, defs, f.crop) and w.time - int(f.crop.tended) >= Clock.DAY:
		return "a blighted crop should want tending daily"
	f.crop["blight"] = 990
	Blight.day(w, defs)
	if String(f.crop.get("failed", "")) != "blight":
		return "blight at its height should take the crop"
	# rotation: a field that grew barley is sown with turnips when there's seed for both
	var g: Dictionary = _fields(w, ["barley"], Vector2i(60, 200))[0]
	g.erase("crop")
	g["grew"] = "barley"
	g["grew_run"] = 2
	var wren = w.pc_entity()
	Inventory.add(wren.inventory, "barley_seed", 10)
	Inventory.add(wren.inventory, "turnip_seed", 10)
	w.ledger_change("barley_seed", 10)
	w.ledger_change("turnip_seed", 10)
	_to_season(w, "spring")
	var job: Dictionary = Farming._unclaimed_job(w, defs, wren, g, null)
	var plants := String(defs.get_def("processes", String(job.get("pid", ""))).get("plants", ""))
	print("  after barley, with the home's seed, the next sowing: %s" % plants)
	if plants == "" or plants == "barley":
		return "rotation should sow something other than barley where barley grew: %s" % [job]
	# 0.70: the home's stores also hold the new crops' seed (Soil.populate), and the rotation may
	# pick any of them; with only barley and turnip seed to hand, it is turnips.
	for s in Places.stores(w, defs, Places.area(w, "homestead")):
		for st in defs.config.soil.seed:
			var n := Inventory.count(s.storage, String(st.item))
			if n > 0:
				Inventory.take(s.storage, String(st.item), n)
				w.ledger_change(String(st.item), -n)
	job = Farming._unclaimed_job(w, defs, wren, g, null)
	plants = String(defs.get_def("processes", String(job.get("pid", ""))).get("plants", ""))
	print("  after barley, with barley and turnip seed, the next sowing: %s" % plants)
	return "" if plants == "turnip" else "rotation should sow turnips where barley grew"


func it_all_round_trips_a_save() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	Disease.fall_ill(w, defs, hale, "cough")
	hale.ai["apart"] = 1
	hale.ai["resist"] = {"flux": 99}
	var store = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	store["mice"] = 345
	var f: Dictionary = _fields(w, ["barley"], Vector2i(30, 200))[0]
	f.crop["blight"] = 120
	f.crop["run"] = 2
	f["grew"] = "turnip"
	f["grew_run"] = 3
	var d1 := Codec.to_dict(w, defs, "x")
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(d1)), defs)
	if r.world == null:
		return "didn't load: %s" % r.error
	var d2 := Codec.to_dict(r.world, defs, "x")
	d1.erase("saved_at_utc")
	d2.erase("saved_at_utc")
	var j1 := Codec.to_json(d1)
	var j2 := Codec.to_json(d2)
	if j1 != j2:
		var i := 0
		while i < mini(j1.length(), j2.length()) and j1[i] == j2[i]:
			i += 1
		return "the saved form changed on a reload, at: %s | %s" % [j1.substr(maxi(0, i - 120), 200), j2.substr(maxi(0, i - 120), 200)]
	var w2 = r.world
	var s2 = null
	for s in w2.structures:
		if int(s.id) == int(store.id):
			s2 = s
	var f2 = null
	for s in w2.structures:
		if int(s.id) == int(f.id):
			f2 = s
	if int(s2.get("mice", 0)) != 345 or int(f2.crop.get("blight", 0)) != 120 or String(f2.get("grew", "")) != "turnip" or int(f2.crop.get("run", 0)) != 2:
		return "mice, blight, run or grew were lost"
	var h2 = w2.entities[hale.id]
	return "" if h2.ai.has("apart") and int(h2.ai.resist.flux) == 99 else "apart or resist were lost"


# --- slow: far villages and the years ------------------------------------------------------

func an_outbreak_in_a_far_village() -> String:
	if not FileAccess.file_exists(EXPORT):
		print("  (skipped: the player's day-6132 export isn't here)")
		return ""
	var r: Dictionary = Store.read_world_file(EXPORT, defs)
	var w = r.world
	w._defs = defs
	var pc = w.pc_entity()
	pc.pos = Vector2i(45, 123)
	pc.action = null
	var east := _people(w).filter(func(e): return Places.home_id(w, e) == "eastmere")
	var start := east.size()
	Disease.fall_ill(w, defs, east[0], "cough")
	Disease.fall_ill(w, defs, east[1], "cough")
	var cases := {}
	var tiers := {}
	for d in 20:
		for h in 24:
			Sim.run(w, defs, Clock.HOUR)
			for n in defs.ids("needs"):
				pc.needs[n] = 100.0
		for e in east:
			tiers[e.tier] = int(tiers.get(e.tier, 0)) + 1
			if Disease.has(e, "cough"):
				cases[e.id] = true
		var pr := Invariants.check(w, defs)
		if not pr.is_empty():
			return "invariants on day %d: %s" % [d, str(pr).left(200)]
	var alive := east.filter(func(e): return e.alive).size()
	print("  Eastmere (%d people, tiers %s): a cough reached %d of them in 20 days; %d alive" % [start, str(tiers), cases.size(), alive])
	if cases.size() < 3:
		return "a cough brought to a far village of %d should reach more than the two who brought it" % start
	return "" if alive >= start / 2 else "an outbreak shouldn't wipe a village out"


func a_skip_of_plenty_bites_but_goes_on() -> String:
	var w := _world(11)
	Skip.begin(w, defs)
	var sick := 0
	var lost := 0
	var seen := 0
	for d in 20 * Clock.year_days(defs.config.calendar):
		Skip.run(w, defs, 1)
		while seen < w.events.size():
			var ev: Dictionary = w.events[seen]
			seen += 1
			if ev.kind == "fell_ill":
				sick += 1
			elif ev.kind == "vermin":
				lost += 1
		seen = mini(seen, w.events.size())
	var places := {}
	for e in _people(w):
		var h := Places.home_id(w, e)
		if world_place(w, h):
			places[h] = int(places.get(h, 0)) + 1
	print("  twenty years skipped: %d fell ill, %d days of mice in the stores; the living by place %s" % [sick, lost, str(places)])
	if sick == 0 or lost == 0:
		return "twenty years should see sickness and mice"
	return "" if places.size() >= 2 else "the villages should go on"


func world_place(w: World, h: String) -> bool:
	return w.place_ids.has(h)
