extends SceneTree
## 0.70: the new crops, the ground's heart and rotation (CLAUDE.md "0.70 crops";
## systems/soil.gd, systems/farming.gd). Oats, rye, rice (in a paddy only), cabbage, onions and
## carrots; a field worn by its crops and more by the same again, coming back while it rests,
## (0.79: manure is gone, so rest and rotation alone bring it back); harvests that feel the
## ground; villagers choosing what to sow by the ground and the field's last crops in the
## bubble, the hourly tier, tier 3 and the day step; a village's fields over years of a skip not wearing out; the new seed given once; saves.
## tests/test_crops070.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_crops070.gd -- [--playtest /abs/world19.json] [--only name] [--years n]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Vocab := preload("res://sim/defs/vocab.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Soil := preload("res://sim/systems/soil.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")

const UTC := "2026-12-03T00:00:00Z"
const NEW_CROPS := ["oats", "rye", "rice", "cabbage", "onion", "carrot"]
const SEEDS := ["oats_seed", "rye_seed", "rice_seed", "cabbage_seed", "onion_seed", "carrot_seed"]

var defs: Defs
var playtest := ""
var years := 8


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	years = int(args.get("years", years))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_data", "the_ground_wears_and_comes_back", "a_harvest_feels_the_ground", "rice_wants_a_paddy",
			"manure_is_gone", "villagers_choose_by_ground_and_last_crops", "a_villager_sows_in_the_bubble",
			"the_hourly_tier_rotates", "the_day_step_rotates", "tier_3_rotates",
			"the_new_seed_comes_once", "it_saves_and_loads", "fields_dont_wear_out_over_a_skip", "the_playtest_world"]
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


# --- helpers -----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	return w


func _to_day(w: World, day: int, hour := 8) -> void:
	var yd := Clock.year_days(defs.config.calendar)
	var target: int = (Clock.day(w.time) / yd) * yd + day
	if target * Clock.DAY + hour * Clock.HOUR < w.time:
		target += yd
	w.time = target * Clock.DAY + hour * Clock.HOUR


func _season_day(season: String) -> int:
	return int(defs.config.calendar.seasons.find(season)) * int(defs.config.calendar.season_days)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _stock(w: World, s, item: String, n: int) -> void:
	Inventory.add(s.storage, item, n)
	w.ledger_change(item, n)


func _clear(w: World, e) -> void:
	for st in e.inventory:
		w.ledger_change(String(st.item), -int(st.qty))
	e.inventory.clear()


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.slice(since).filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _work(w: World, e, pid: String) -> String:
	var c: Dictionary = Work.check(w, defs, e, pid)
	if c.why != "":
		return c.why
	Work._complete(w, defs, e, pid, c.source)
	return ""


## A 2x2 field's top-left on open dry ground near `from`: with water touching it (`wet`) or none
## within two tiles, nothing standing on it or beside it. (-1, -1) if none.
func _site(w: World, from: Vector2i, wet: bool) -> Vector2i:
	for r in range(0, 90):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if _fits(w, p, wet):
					return p
	return Vector2i(-1, -1)


func _fits(w: World, p: Vector2i, wet: bool) -> bool:
	var water := false
	for y in range(p.y - 2, p.y + 4):
		for x in range(p.x - 2, p.x + 4):
			var q := Vector2i(x, y)
			if not w.map.in_bounds(q):
				return false
			var inner: bool = x >= p.x and x < p.x + 2 and y >= p.y and y < p.y + 2
			var ring: bool = x >= p.x - 1 and x <= p.x + 2 and y >= p.y - 1 and y <= p.y + 2
			if inner and (not w.map.walkable(q) or w.map.has_tag(q, "water") or w.map.has_tag(q, "forest")):
				return false
			if ring and w.structure_at(q) != null:
				return false
			if w.map.has_tag(q, "water"):
				if ring:
					water = true
				elif not wet:
					return false
	return water if wet else not water


## A field at a site near `from`, with the player beside it (on it).
func _field(w: World, from: Vector2i, wet := false) -> Dictionary:
	var p := _site(w, from, wet)
	if p.x < 0:
		return {}
	var f := w.add_structure(defs, "field", p)
	return f


func _stand_on(w: World, e, f: Dictionary) -> void:
	e.action = null
	e.pos = Vector2i(int(f.pos[0]), int(f.pos[1]))


func _ripen(w: World, f: Dictionary) -> void:
	var c: Dictionary = f.crop
	c.progress = float(defs.get_def("crops", String(c.id)).grow_days)


# --- scenarios ---------------------------------------------------------------------------------

func the_data() -> String:
	for c in NEW_CROPS:
		var cd: Dictionary = defs.get_def("crops", c)
		if cd.is_empty() or not cd.has("soil_draw") or not cd.has("soil_hunger"):
			return "crop %s with its soil" % c
		var sown := false
		for pid in defs.ids("processes"):
			if String(defs.get_def("processes", pid).get("plants", "")) == c:
				sown = true
		if not sown:
			return "a sowing for %s" % c
	for c in ["barley", "turnip", "flax", "hemp"]:
		if not defs.get_def("crops", c).has("soil_draw"):
			return "%s draws on the ground" % c
	if not bool(defs.get_def("crops", "rice").get("paddy", false)):
		return "rice is a paddy crop"
	for pid in ["cook_oat_porridge", "bake_rye_bread", "cook_pottage", "feed_goat_oats", "feed_sheep_oats", "feed_hen_oats"]:
		if defs.get_def("processes", pid).is_empty():
			return "process %s" % pid
	# niches: rye minds tired ground least and stands the most frost of the grains; rice yields most
	var rye: Dictionary = defs.get_def("crops", "rye")
	var barley: Dictionary = defs.get_def("crops", "barley")
	if float(rye.soil_hunger) >= float(barley.soil_hunger) or float(rye.frost_below_c) >= float(barley.frost_below_c):
		return "rye is the crop for poor and cold ground"
	if Soil._food(defs, "rice")[0] <= Soil._food(defs, "barley")[0]:
		return "rice gives the most"
	# oats feed beasts: after the staple
	for kind in ["goat", "sheep", "hen"]:
		var fps: Array = Livestock.feed_processes(defs, kind)
		if fps.is_empty() or not ("feed_%s_oats" % kind) in fps or fps[0] == "feed_%s_oats" % kind:
			return "%s eats oats after its staple: %s" % [kind, fps]
	# icons drawn
	for it in ["oats_seed", "oats", "rye_seed", "rye", "rice_seed", "rice", "cabbage_seed", "cabbage", "onion_seed", "onion", "carrot_seed", "carrot", "rye_bread", "pottage"]:
		var icon := String(defs.get_def("items", it).get("icon", ""))
		if icon == "" or not FileAccess.file_exists("res://art/icons/%s.png" % icon):
			return "an icon for %s (%s)" % [it, icon]
	print("  crops: %s" % ", ".join(defs.ids("crops")))
	return ""


func the_ground_wears_and_comes_back() -> String:
	var w := _world()
	var f := _field(w, Vector2i(100, 100))
	if f.is_empty():
		return "a site"
	var c := Soil.cfg(defs)
	# a harvest takes its draw; the same crop again more
	Soil.harvested(defs, f, {"id": "barley", "run": 1})
	if Soil.level(f) != 1000 - 80:
		return "one barley harvest takes 80: %d" % Soil.level(f)
	Soil.harvested(defs, f, {"id": "barley", "run": 2})
	var again := 80 + roundi(80 * float(c.same_mult))
	if Soil.level(f) != 1000 - 80 - again:
		return "barley again takes %d: %d" % [again, Soil.level(f)]
	if Soil.draw(defs, "barley", 9) != roundi(80 * (1.0 + float(c.same_mult) * int(c.same_most))):
		return "the run counts to same_most"
	# never below least
	f["soil"] = int(c.least) + 5
	Soil.harvested(defs, f, {"id": "cabbage", "run": 4})
	if Soil.level(f) != int(c.least):
		return "the ground never wears below least: %d" % Soil.level(f)
	# rests bare faster than under a crop
	var g := _field(w, Vector2i(110, 100))
	f["soil"] = 500
	g["soil"] = 500
	g["crop"] = {"id": "barley", "sown": w.time, "progress": 1.0, "tended": w.time, "neglect": 0, "failed": ""}
	Soil.day(w, defs)
	var fb := Soil.level(f) - 500
	var gb := Soil.level(g) - 500
	if fb != ceili(500 * float(c.recover_bare)) or gb != ceili(500 * float(c.recover_growing)) or fb <= gb:
		return "a day's rest: bare +%d, growing +%d" % [fb, gb]
	# full is not written
	f["soil"] = 999
	Soil.day(w, defs)
	if f.has("soil"):
		return "full heart is not written"
	# the yearly sum: rotated settles high, one crop year on year low
	var rot := _years_of(["barley", "oats", "turnip", "rye"], 20)
	var mono := _years_of(["barley"], 20)
	print("  after 20 years: rotated %d, barley every year %d" % [rot, mono])
	if rot < 800 or mono > 650 or mono < int(c.least):
		return "rotated settles about nine tenths, one crop about half: %d, %d" % [rot, mono]
	return _problems(w)


## A field's heart at the end of `n` years of one sowing a spring (grown 20 days), the crops in turn.
func _years_of(order: Array, n: int) -> int:
	var f := {"type": "field", "pos": [0, 0]}
	var c := Soil.cfg(defs)
	var run := 0
	var last := ""
	for y in n:
		var crop: String = order[y % order.size()]
		run = run + 1 if crop == last else 1
		for d in 20:
			f["soil"] = mini(1000, Soil.level(f) + maxi(1, ceili(float(1000 - Soil.level(f)) * float(c.recover_growing)))) if Soil.level(f) < 1000 else 1000
		Soil.harvested(defs, f, {"id": crop, "run": run})
		last = crop
		for d in 40:
			f["soil"] = mini(1000, Soil.level(f) + maxi(1, ceili(float(1000 - Soil.level(f)) * float(c.recover_bare)))) if Soil.level(f) < 1000 else 1000
	return Soil.level(f)


func a_harvest_feels_the_ground() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var got := {}
	for crop in ["barley", "rye"]:
		for heart in [1000, 450]:
			var total := 0
			for i in 6:
				var f := _field(w, Vector2i(100 + i * 5, 120 if crop == "barley" else 130))
				f["soil"] = heart
				f["crop"] = {"id": crop, "sown": w.time, "progress": 0.0, "tended": w.time, "neglect": 0, "failed": ""}
				_ripen(w, f)
				_stand_on(w, pc, f)
				_clear(w, pc)
				var why := _work(w, pc, "harvest")
				if why != "":
					return "harvesting %s: %s" % [crop, why]
				total += Inventory.count(pc.inventory, crop)
				var h: Array = _events(w, "harvested")
				if heart < 1000 and int(h[-1].data.get("soil", -1)) != heart:
					return "the harvest says the ground it grew in"
				if Soil.level(f) >= heart:
					return "a harvest takes from the ground"
			got["%s %d" % [crop, heart]] = total
			_clear(w, pc)
	var bk := float(got["barley 450"]) / float(got["barley 1000"])
	var rk := float(got["rye 450"]) / float(got["rye 1000"])
	print("  six harvests: %s (barley keeps %.2f on tired ground, rye %.2f)" % [got, bk, rk])
	if bk > 0.75 or rk < 0.82 or got["rye 450"] <= got["barley 450"] * 0.85:
		return "tired ground hurts barley much more than rye: %s" % [got]
	return _problems(w)


func rice_wants_a_paddy() -> String:
	var w := _world()
	_to_day(w, 2)
	var pc = w.pc_entity()
	var dry := _field(w, pc.pos)
	var wet := _field(w, pc.pos, true)
	if dry.is_empty() or wet.is_empty():
		return "sites (dry %s, wet %s)" % [dry.get("pos"), wet.get("pos")]
	if Soil.paddy(w, defs, dry) or not Soil.paddy(w, defs, wet):
		return "which is a paddy"
	_give(w, pc, "rice_seed", 8)
	_stand_on(w, pc, dry)
	var why: String = Work.check(w, defs, pc, "sow_rice").why
	if not why.contains("paddy"):
		return "rice on dry ground is refused with why: '%s'" % why
	if Work.check(w, defs, pc, "sow_barley").why.contains("paddy"):
		return "barley wants no paddy"
	_stand_on(w, pc, wet)
	why = _work(w, pc, "sow_rice")
	if why != "" or String(Farming.crop_of(wet).get("id", "")) != "rice":
		return "rice in a paddy: %s" % why
	print("  paddy at %s; dry field at %s says: %s" % [wet.pos, dry.pos, Soil.sow_refusal(w, defs, dry, "rice")])
	return _problems(w)


## 0.79 (the designer: "remove manure as an item (including wherever it might be used, like on
## fields)"): no manure, no spreading it, no field work of that kind; a field's heart comes back
## by resting, and a field an older world manured keeps the heart it has.
func manure_is_gone() -> String:
	if defs.has("items", "manure") or defs.has("processes", "spread_manure") or "manure" in Vocab.CROP_WORK:
		return "manure and spreading it are gone"
	if Soil.cfg(defs).has("manure_per") or Soil.cfg(defs).has("manure_below"):
		return "the ground's config has no manure in it"
	var w := _world()
	var pc = w.pc_entity()
	var f := _field(w, pc.pos)
	f["soil"] = 900   # (as an older world's manured field might be)
	_stand_on(w, pc, f)
	var opts := {}
	for o in Work.options(w, defs, pc):
		opts[o[0]] = o[1]
	if opts.has("spread_manure"):
		return "Do offers no spreading"
	if Soil.level(f) != 900:
		return "an older world's field keeps the heart it has: %d" % Soil.level(f)
	return _problems(w)


## A household's next sowing of a field set up as asked; the crop's id or "".
func _sows(w: World, e, f: Dictionary, grew := "", run := 1, before := "") -> String:
	f.erase("crop")
	f.erase("grew")
	f.erase("before")
	if grew != "":
		f["grew"] = grew
		f["grew_run"] = run
	if before != "":
		f["before"] = before
	var home := Places.home_area(w, e)
	var job := Farming._unclaimed_job(w, defs, e, f, Places.store(w, defs, e, home), false, {})
	if job.is_empty():
		return ""
	var d: Dictionary = defs.get_def("processes", String(job.pid))
	return String(d.get("plants", "?"))


func villagers_choose_by_ground_and_last_crops() -> String:
	var w := _world()
	_to_day(w, 2)
	var hale = _who(w, "Hale")
	var home := Places.home_area(w, hale)
	var store = Places.store(w, defs, hale, home)
	for s in SEEDS + ["barley_seed", "turnip_seed"]:
		if Places.count_at(w, defs, home, s) < 8:
			_stock(w, store, s, 8)
	for food in ["barley", "oats", "rye", "turnip", "cabbage", "onion", "carrot", "rice"]:
		_stock(w, store, food, 2)   # nothing lacking: the ground and the last crops decide
	var f := _field(w, Places.area(w, Places.home_id(w, hale)).get_center())
	var other := _field(w, Places.area(w, Places.home_id(w, hale)).get_center() + Vector2i(6, 0))
	var seen := {}
	# full heart, nothing grown: the most food
	seen["fresh"] = _sows(w, hale, f)
	seen["after barley"] = _sows(w, hale, f, "barley")
	seen["after barley, barley"] = _sows(w, hale, f, "barley", 2)
	seen["after oats, barley before"] = _sows(w, hale, f, "oats", 1, "barley")
	f["soil"] = 450
	seen["tired, after barley"] = _sows(w, hale, f, "barley")
	f["soil"] = 300
	seen["worn out"] = _sows(w, hale, f, "rye")
	f.erase("soil")
	var wet := _field(w, Places.area(w, Places.home_id(w, hale)).get_center(), true)
	seen["paddy"] = _sows(w, hale, wet) if not wet.is_empty() else "rice"
	seen["paddy after rice"] = _sows(w, hale, wet, "rice") if not wet.is_empty() else "x"
	# summer: barley and oats out of season
	_to_day(w, _season_day("summer") + 2)
	seen["summer, after rye"] = _sows(w, hale, f, "rye")
	# lacking: the household has no cabbage at all
	_to_day(w, 2)
	var took := Places.take_at(w, defs, home, "cabbage", 99, store)
	w.ledger_change("cabbage", -int(took.qty))
	seen["no cabbage at home, after barley"] = _sows(w, hale, f, "barley")
	print("  %s" % [seen])
	if seen.fresh != "barley":
		return "fresh good ground with nothing lacking: the most food, barley (%s)" % seen.fresh
	if seen["after barley"] == "barley" or seen["after barley, barley"] == "barley":
		return "not barley after barley: %s" % [seen]
	if seen["after oats, barley before"] == "barley" or seen["after oats, barley before"] == "oats":
		return "the crop before last is weighed too: %s" % seen["after oats, barley before"]
	if seen["tired, after barley"] != "rye":
		return "rye on tired ground: %s" % seen["tired, after barley"]
	if seen["worn out"] != "":
		return "a worn-out field rests while there's another: %s" % seen["worn out"]
	if seen.paddy != "rice" or seen["paddy after rice"] == "rice":
		return "rice in the paddy, then something else: %s, %s" % [seen.paddy, seen["paddy after rice"]]
	if seen["summer, after rye"] in ["barley", "oats", "rye", ""]:
		return "a summer sowing after rye: %s" % seen["summer, after rye"]
	if seen["no cabbage at home, after barley"] != "cabbage":
		return "what the house has none of is wanted: %s" % seen["no cabbage at home, after barley"]
	# the only field never rests
	other.erase("grew")
	for s in w.structures.duplicate():
		if Farming.is_field(defs, s) and s != f and Places.on_outskirts(w, home, Vector2i(s.pos[0], s.pos[1])):
			w.structures.erase(s)
	w.index_structures(defs)
	f["soil"] = 300
	if _sows(w, hale, f, "rye") == "":
		return "a household's only field is sown however tired"
	return _problems(w)


func a_villager_sows_in_the_bubble() -> String:
	var w := _world()
	_to_day(w, 2, 9)
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var home := Places.home_area(w, hale)
	var store = Places.store(w, defs, hale, home)
	for s in w.structures:
		if Farming.is_field(defs, s):
			s["crop"] = {"id": "turnip", "sown": w.time, "progress": 1.0, "tended": w.time, "neglect": 0, "failed": ""}   # (every other field busy)
	var f := _field(w, home.get_center())
	f["grew"] = "barley"
	f["grew_run"] = 1
	f["soil"] = 600
	_stock(w, store, "oats_seed", 8)
	_stock(w, store, "barley_seed", 8)
	Tiers.update(w, defs)
	if hale.tier != 1:
		return "Hale in the bubble"
	var seen := w.events.size()
	for h in 16:
		Sim.run(w, defs, Clock.HOUR)
		for k in defs.ids("needs"):
			pc.needs[k] = 100.0
		if Farming.crop_of(f).size() > 0:
			break
	var sow := _events(w, "sowed", seen).filter(func(ev): return int(ev.data.field) == int(f.id))
	if sow.is_empty():
		return "the household sows the tired field"
	var who = w.entities[int(sow[0].who[0])]
	if who.id == w.pc or who.tier != 1:
		return "a villager in the bubble sowed"
	if String(Farming.crop_of(f).get("id", "")) == "barley":
		return "not barley again"
	print("  %s sowed %s" % [who.name, Farming.crop_of(f).id])
	return _problems(w)


## Brackenford's fields set bare with last crops, its store holding the new seed.
func _ready_brackenford(w: World) -> Array:
	var orrin = _who(w, "Orrin")
	var home := Places.home_area(w, orrin)
	var store = Places.store(w, defs, orrin, home)
	var fields := Farming.fields_in(w, defs, home)
	for f in fields:
		f.erase("crop")
		f["grew"] = "barley"
		f["grew_run"] = 2
	fields[0]["soil"] = 600
	for s in SEEDS + ["barley_seed"]:
		_stock(w, store, s, 12)
	return fields


func the_hourly_tier_rotates() -> String:
	var w := _world()
	_to_day(w, 2, 7)
	var fields := _ready_brackenford(w)
	Tiers.update(w, defs)
	var seen := w.events.size()
	for h in 30:
		Sim.run(w, defs, Clock.HOUR)
	var sown := {}
	var tier2 := 0
	for ev in _events(w, "sowed", seen):
		var who = w.entities.get(int(ev.who[0]))
		if who != null and who.tier == 2:
			tier2 += 1
		sown[int(ev.data.field)] = String(ev.data.crop)
	print("  Brackenford away: %s" % [sown])
	if tier2 == 0 or sown.is_empty():
		return "the hourly tier sows (by tier 2: %d)" % tier2
	for f in fields:
		if String(sown.get(int(f.id), "")) == "barley":
			return "barley again in the hourly tier"
	return _problems(w)


func the_day_step_rotates() -> String:
	var w := _world()
	_to_day(w, 2, 7)
	var fields := _ready_brackenford(w)
	var orrin = _who(w, "Orrin")
	var home := Places.home_area(w, orrin)
	var store = Places.store(w, defs, orrin, home)
	w.skipping = true
	var used := 0.0
	for e in Priorities.members(w, "brackenford"):
		used += Farming.member_day(w, defs, e, home, store, 10.0)
	w.skipping = false
	var sown := {}
	for f in fields:
		sown[int(f.id)] = String(Farming.crop_of(f).get("id", ""))
	print("  Brackenford's day step (%.1f h): %s, heart %d" % [used, sown, Soil.level(fields[0])])
	for fid in sown:
		if sown[fid] == "barley" or sown[fid] == "":
			return "every field sown, none to barley again: %s" % [sown]
	return _problems(w)


func tier_3_rotates() -> String:
	var w := _world(11)
	_to_day(w, 2, 0)
	var pc = w.pc_entity()
	for i in 20:
		Sim.run(w, defs, Clock.MINUTE)
	var east := Places.area(w, "eastmere")
	var people := Priorities.members(w, "eastmere").filter(func(o): return o.id != w.pc)
	if people.is_empty():
		return "Eastmere lives"
	var home := Places.home_area(w, people[0])
	var store = Places.store(w, defs, people[0], home)
	var fields := Farming.fields_in(w, defs, home)
	if fields.is_empty():
		var f := _field(w, east.get_center())
		fields = [f]
	for f in fields:
		f.erase("crop")
		f["grew"] = "barley"
		f["grew_run"] = 3
	for s in SEEDS + ["barley_seed"]:
		_stock(w, store, s, 12)
	for i in 20:
		Sim.run(w, defs, Clock.MINUTE)
	var far := people.filter(func(o): return o.tier == 3).size()
	if far == 0:
		return "Eastmere far (tier 3): tiers %s" % [people.map(func(o): return o.tier)]
	var seen := w.events.size()
	for h in 48:
		Sim.run(w, defs, Clock.HOUR)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
	var sown := {}
	var by3 := 0
	for ev in _events(w, "sowed", seen):
		var who = w.entities.get(int(ev.who[0]))
		if who != null and Places.home_id(w, who) == "eastmere":
			sown[int(ev.data.field)] = String(ev.data.crop)
			by3 += 1
	print("  Eastmere far (%d in tier 3): %s" % [far, sown])
	if sown.is_empty():
		return "tier 3 sows"
	for fid in sown:
		if sown[fid] == "barley":
			return "barley a fourth time in tier 3"
	return _problems(w)


func the_new_seed_comes_once() -> String:
	var w := _world()
	var hs = w.entities[w.homestead]
	if not hs.ai.has(Soil.MARK):
		return "stamped at founding"
	var have := {}
	var wet := {}
	for pid in w.place_ids:
		var area := Places.area(w, String(pid))
		if Places.store(w, defs, null, area) == null:
			continue
		have[pid] = []
		for s in SEEDS:
			if Places.count_at(w, defs, area, s) > 0:
				have[pid].append(s)
		wet[pid] = Soil._water_near(w, area.grow(4))
		if ("rice_seed" in have[pid]) != bool(wet[pid]):
			return "%s: rice seed only where water is near (%s, wet %s)" % [pid, have[pid], wet[pid]]
		if not "oats_seed" in have[pid] or not "carrot_seed" in have[pid]:
			return "%s gets the new seed: %s" % [pid, have[pid]]
	print("  a new world's villages: %s" % [have])
	# an older world: no stamp, no seed: given once; again on a reload, nothing
	var d := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(d, defs)
	var w2: World = r.world
	if w2 == null or Invariants.count_items(w2).get("oats_seed", 0) != Invariants.count_items(w).get("oats_seed", 0):
		return "a reload gives nothing again"
	hs = w2.entities[w2.homestead]
	hs.ai.erase(Soil.MARK)
	for s in w2.structures:
		if s.has("storage"):
			for it in SEEDS:
				var n := Inventory.count(s.storage, it)
				if n > 0:
					Inventory.take(s.storage, it, n)
					w2.ledger_change(it, -n)
	var given: Array = Soil.populate(w2, defs)
	if given.is_empty() or not Soil.populate(w2, defs).is_empty():
		return "an older world gets it once: %d then more" % given.size()
	return "" if Invariants.check(w2, defs).is_empty() else "invariants: %s" % [Invariants.check(w2, defs)]


func it_saves_and_loads() -> String:
	var w := _world()
	var f := _field(w, Vector2i(100, 100))
	f["soil"] = 612
	f["grew"] = "oats"
	f["grew_run"] = 2
	f["before"] = "barley"
	var d := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return "loads: %s" % r.error
	var g = r.world.structure_at(Vector2i(int(f.pos[0]), int(f.pos[1])))
	if g == null or int(g.get("soil", -1)) != 612 or String(g.get("before", "")) != "barley":
		return "soil and the crop before come back: %s" % [g]
	var d1 := Codec.to_dict(r.world, defs, "t")
	var r2 := Codec.from_dict(d1, defs)
	var d2 := Codec.to_dict(r2.world, defs, "t") if r2.world != null else {}
	var differ := []
	for k in d1:
		if k == "saved_at_utc":
			continue   # 0.83: the clock on the wall, not the world (two saves a second apart differ)
		if JSON.stringify(d1[k]) != JSON.stringify(d2.get(k)):
			differ.append(k)
	if not differ.is_empty():
		return "a reload saves the same: %s differ" % [differ]
	for k in d1.structures.size():
		if JSON.stringify(d1.structures[k]) != JSON.stringify(d.structures[k]):
			return "the structures save as they were: %s against %s" % [d1.structures[k], d.structures[k]]
	return ""


## Years of a skip on a fresh world: every village's fields stay in heart, the crops vary, and
## the harvests hold up year on year.
func fields_dont_wear_out_over_a_skip() -> String:
	var w := _world(5)
	return _skip_report(w, years, "fresh seed 5")


func _skip_report(w: World, n: int, what: String) -> String:
	var yd := Clock.year_days(defs.config.calendar)
	Skip.begin(w, defs)
	var lines := PackedStringArray()
	var food_by_year := []
	var crops_by_year := []
	var worst := 1000
	var mean_last := 0.0
	var means := []
	var nfields := 0
	for y in n:
		var crops := {}
		var food := [0, 0]   # the food the fields gave, and how many food harvests gave it
		var since := [w.time]
		var counted := {}
		Skip.run(w, defs, yd, func(_d):   # (the log is purged as it goes: read each day's harvests as they come)
			for i in range(w.events.size() - 1, -1, -1):
				var ev: Dictionary = w.events[i]
				if int(ev.t) < since[0]:
					break
				var key := "%d|%d" % [int(ev.t), int(ev.data.get("field", -1))]
				if ev.kind == "harvested" and not counted.has(key):
					counted[key] = true
					crops[String(ev.data.crop)] = int(crops.get(String(ev.data.crop), 0)) + 1
					var got := 0
					for it in ev.data.get("made", {}):
						got += int(ev.data.made[it]) * int(defs.get_def("items", String(it)).get("properties", {}).get("nutrition", 0))
					food[0] += got
					if got > 0:
						food[1] += 1
			since[0] = w.time)
		var sum := 0
		nfields = 0
		var low := 1000
		for s in w.structures:
			if not Farming.is_field(defs, s):
				continue
			nfields += 1
			sum += Soil.level(s)
			low = mini(low, Soil.level(s))
		worst = mini(worst, low)
		food_by_year.append(roundi(float(food[0]) / float(food[1])) if food[1] > 0 else -1)
		crops_by_year.append(crops)
		mean_last = float(sum) / maxf(1.0, float(nfields))
		means.append(mean_last)
		var folk := {}
		for e in w.living_people():
			var h := String(Places.home_id(w, e))
			folk[h] = int(folk.get(h, 0)) + 1
		lines.append("  year %d: %d fields, heart mean %d%% least %d%%; harvests %s; food %d in %d; people %s" % [y + 1, nfields, roundi(mean_last / 10.0), low / 10, crops, food[0], food[1], folk])
	print("  %s:\n%s" % [what, "\n".join(lines)])
	if nfields == 0:
		return "fields to look at"
	if mean_last < 650.0:
		return "the fields' heart holds: mean %.0f after %d years" % [mean_last, n]
	# Ground sown twice a year settles near three quarters and stays there (1.3.2's hundred-year run: a mean
	# of 77 to 87 at every tenth year). One year against another is weather: the last two are held to that.
	if n >= 4 and (float(means[n - 1]) + float(means[n - 2])) / 2.0 < 700.0:
		return "the fields settle near three quarters, not wear on down: %s" % [means.map(func(x): return roundi(x / 10.0))]
	if worst < int(Soil.cfg(defs).rest_below) - 120:
		return "no field worn out (least %d)" % worst
	var kinds := {}
	for c in crops_by_year:
		for k in c:
			kinds[k] = true
	if kinds.size() < 5:
		return "the crops vary: %s" % [kinds.keys()]
	if n >= 4:   # food a harvest, not the year's total: a village that empties leaves its fields bare, and that's not the ground
		var yields: Array = food_by_year.filter(func(x): return x >= 0)
		if yields.size() >= 4:
			var early: float = float(yields[0] + yields[1]) / 2.0
			var late: float = float(yields[-1] + yields[-2]) / 2.0
			if early > 0.0 and late < early * 0.6:
				return "the harvests hold up (food a harvest): %s" % [food_by_year]
	return ""


func the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no playtest world given: skipped)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "the playtest world doesn't load: %s" % r.error
	var w: World = r.world
	w._defs = defs
	var have := {}
	for pid in w.place_ids:
		var got := []
		for s in SEEDS:
			var n := Places.count_at(w, defs, Places.area(w, String(pid)), s)
			if n > 0:
				got.append("%s %d" % [s.trim_suffix("_seed"), n])
		have[pid] = got
	print("  the new seed: %s" % [have])
	if not w.entities[w.homestead].ai.has(Soil.MARK):
		return "the playtest world is stamped"
	var paddies := 0
	for s in w.structures:
		if Farming.is_field(defs, s) and Soil.paddy(w, defs, s):
			paddies += 1
	print("  paddies among its fields: %d" % paddies)
	var p0: Array = Array(Invariants.check(w, defs))
	if not p0.is_empty():
		print("  invariants on load (its own): %s" % [p0])
	Sim.run(w, defs, 6 * Clock.HOUR)
	var p1: Array = Array(Invariants.check(w, defs)).filter(func(x): return not x in p0)
	if not p1.is_empty():
		return "invariants after six hours: %s" % [p1]
	var d := Codec.to_dict(w, defs, "t")
	var r2 := Codec.from_dict(d, defs)
	if r2.world == null:
		return "it saves and loads"
	return _skip_report(r2.world, mini(years, 3), "the playtest world skipped")
