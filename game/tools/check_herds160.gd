extends SceneTree
## 1.6 herds and hides (the designer, 2026-12-30: "Cows give three hides, remove the "Cowhide" item... Make
## oxcart require the hides... Villagers should also slaughter goats, sheep, and chickens that won't survive
## the winter. They should also slaughter them if they're starving"; "Noone ever slaughters cats or dogs";
## "Could we do rumours for herds as well?"): hides from cows and pigs and none from the starved; an older
## world's cowhides made three hides each, once; pelts for an ordinary hunter; a snare line for a household
## short of hides; an oxcart's hides; the winter's killing reckoned from the feed, in every tier and in the
## player's own village; pets left alone, and strays in the food chain; word of the feral herds and its mark.
## tests/test_herds160.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_herds160.gd -- --fixtures /abs/fixtures/saves/releases [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Cattle := preload("res://sim/systems/cattle.gd")
const Feral := preload("res://sim/systems/feral.gd")
const HerdTales := preload("res://sim/systems/herd_tales.gd")
const News := preload("res://sim/systems/news.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Snares := preload("res://sim/systems/snares.gd")
const Land := preload("res://sim/systems/land.gd")
const Haulage := preload("res://sim/systems/haulage.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Building := preload("res://sim/systems/building.gd")
const Pets := preload("res://sim/systems/pets.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const NewsText := preload("res://view/news_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-27T00:00:00Z"
const V := "brackenford"
const FEED := ["hay", "roots", "turnip", "barley", "oats", "carrot", "cabbage", "barley_seed", "oats_seed"]

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = String(args.get("fixtures", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["cows_give_three_hides_and_pigs_one", "a_starved_beast_leaves_nothing", "old_cowhides_are_three_hides_once",
			"an_ordinary_hunter_gets_a_pelt", "short_of_hides_they_set_snares",
			"an_oxcart_takes_hides", "crafts_leave_a_carts_hides",
			"the_winters_killing", "enough_feed_and_none_are_killed", "a_starving_beast_is_slaughtered_first", "a_crowded_pen_is_thinned",
			"the_players_village_too", "pets_are_never_slaughtered", "strays_are_in_the_food_chain",
			"a_stray_walks_off_and_is_tamed_again", "none_strays_from_beside_its_keeper", "two_that_stray_go_together", "villagers_fetch_a_stray_back",
			"herds_are_told_of", "a_herds_mark_goes_once_looked_for", "a_herd_that_moved"]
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
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)
	return w


func _to(w: World, season: String, day: int, hour := 9) -> void:
	var sd := int(defs.config.calendar.season_days)
	var yd := Clock.year_days(defs.config.calendar)
	var target: int = (Clock.day(w.time) / yd) * yd + int(defs.config.calendar.seasons.find(season)) * sd + day
	if target * Clock.DAY + hour * Clock.HOUR < w.time:
		target += yd
	w.time = target * Clock.DAY + hour * Clock.HOUR


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 4)]


func _place(w: World, pid: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == pid:
			return p
	return {}


func _of(w: World, place: String, kind: String) -> Array:
	return Livestock.owned(w, place).filter(func(a): return a.alive and a.animal == kind)


## `n` of `kind` kept by `place`, in its pen (grown, fed).
func _herd(w: World, place: String, kind: String, n: int, tier := 2) -> Array:
	var area := Places.area(w, place)
	var pen = Livestock.nearest_pen(w, defs, area, area.get_center())
	var out := []
	for i in n:
		out.append(Livestock.keep(w, defs, kind, place, Livestock.pen_tile(w, defs, pen, area.get_center()) if pen != null else area.get_center(), tier))
	return out


## Every beast a place keeps gone, and what its stores hold of `items`.
func _bare(w: World, place: String, items: Array) -> void:
	for a in Livestock.owned(w, place):
		Animals.remove(w, a)
	_no(w, place, items)


## Its beasts loose about the home: no pen over its room to starve them in the grass.
func _no_pens(w: World, place: String) -> void:
	var area := Places.area(w, place).grow(12)
	w.structures = w.structures.filter(func(s): return not (Livestock.is_pen(defs, s) and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))))
	w.index_structures(defs)
	load("res://sim/systems/pens.gd").forget(w, place)


func _no(w: World, place: String, items: Array) -> void:
	for s in Places.stores(w, defs, Places.area(w, place)):
		for st in s.storage.duplicate():
			if String(st.item) in items:
				w.ledger_change(String(st.item), -int(st.qty))
				s.storage.erase(st)
	for m in Places.members(w, place):
		for st in m.inventory.duplicate():
			if String(st.item) in items:
				w.ledger_change(String(st.item), -int(st.qty))
				m.inventory.erase(st)


func _stock(w: World, place: String, item: String, n: int) -> void:
	for s in Places.stores(w, defs, Places.area(w, place)):
		if Places.accepts(defs, s, item):
			Inventory.add(s.storage, item, n)
			w.ledger_change(item, n)
			return


func _in(w: World, place: String, item: String) -> int:
	var n := Inventory.count(Places.stock(w, defs, Places.area(w, place)), item)
	for m in Places.members(w, place):
		n += Inventory.count(m.inventory, item)
	return n


func _day(w: World, place: String) -> void:
	Livestock.day(w, defs, _place(w, place), Places.members(w, place), null)


func _killed(w: World) -> Array:
	return w.events.filter(func(ev): return ev.kind == "slaughtered")


# --- hides ------------------------------------------------------------------------------------

func cows_give_three_hides_and_pigs_one() -> String:
	if defs.has("items", "cowhide") or defs.has("processes", "tan_cowhide"):
		return "the cowhide and its tanning are gone from the data"
	var w := _world()
	var hand = Places.members(w, V).filter(func(m): return m.id != w.pc)[0]
	for pair in [["cow", 3], ["pig", 1], ["goat", 1], ["sheep", 1], ["hen", 0]]:
		_no(w, V, ["hide", "raw_meat", "knife", "steel_knife", "stone_knife"])
		var a = _herd(w, V, pair[0], 1)[0]
		var got: Dictionary = Livestock.slaughter(w, defs, hand, a)
		if int(got.get("hide", 0)) != int(pair[1]):
			return "a %s gives %d hides: %s" % [pair[0], pair[1], got]
	return _problems(w)


## The designer: "starving animals still leave nothing behind".
func a_starved_beast_leaves_nothing() -> String:
	var w := _world()
	_to(w, "winter", 3)
	_bare(w, V, FEED)
	var a = _herd(w, V, "pig", 1)[0]
	var before := _in(w, V, "hide") + _in(w, V, "raw_meat")
	a.needs["food"] = 0.0
	a.ai["starving_since"] = w.time - 30 * Clock.DAY
	Livestock._live(w, defs, a, Clock.HOUR, false)
	if a.alive:
		return "it starves"
	if _in(w, V, "hide") + _in(w, V, "raw_meat") != before or w.map == null:
		return "nothing comes of it"
	return _problems(w)


## A world a build before wrote, with cowhides wherever one could lie: each is three hides, nothing lost,
## and a world written since is left alone.
func old_cowhides_are_three_hides_once() -> String:
	if fixtures == "":
		return "--fixtures not given"
	for file in ["v17_release_122.json", "v17_release_155.json"]:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixtures.path_join(file)))
		if d.has("hide160"):
			return "%s is from before" % file
		var hides := int(d.ledger.get("hide", 0))
		var cows := 0
		var spots := {"pack": 0, "store": 0, "raft": 0}
		var person = null
		for e in d.entities:
			if String(e.kind) != "person" or not bool(e.get("alive", true)):
				continue
			if int(e.id) == int(d.pc):   # (at work in the bubble)
				person = e
			if int(spots.pack) < 3:   # (green, as they were: part gone off)
				e.inventory.append({"item": "cowhide", "qty": 2.0, "spoil": 40.0})
				spots.pack += 1
				cows += 2
		var kept_in = null
		for s in d.structures:
			if s.get("storage") is Array and int(spots.store) < 2 and String(s.type) in ["storehouse", "hut", "chest", "longhouse", "store"]:
				s.storage.append({"item": "cowhide", "qty": 1.0, "spoil": 3.0})
				s.storage.append({"item": "hide", "qty": 2.0, "spoil": 0.0})
				hides += 2
				spots.store += 1
				cows += 1
				if kept_in == null:
					kept_in = s
					s["kept"] = {"%d:cowhide" % int(person.id): 1.0}
		if int(spots.store) < 2:
			return "%s: no stores to put one in" % file
		d.ledger["cowhide"] = float(d.ledger.get("cowhide", 0)) + cows
		d.ledger["hide"] = float(hides)
		person.action = {"type": "work", "process": "tan_cowhide", "progress": 600.0, "done": 0.0}
		person.ai["news"] = [{"k": "prices", "p": V, "t": d.clock.game_seconds, "w": {"cowhide": 80.0, "hide": 20.0}, "id": "prices|x"}]
		d.events.append({"t": d.clock.game_seconds, "kind": "slaughtered", "who": [person.id], "data": {"animal": "cow", "drops": {"cowhide": 1.0, "raw_meat": 10.0}, "place": V}})
		var r := Codec.from_dict(d, defs)
		if r.world == null or not r.problems.is_empty():
			return "%s opens with nothing dropped: %s %s" % [file, r.error, r.problems]
		var w: World = r.world
		w._defs = defs
		if int(w.ledger.get("hide", 0)) != hides + 3 * cows or w.ledger.get("cowhide", 0) != 0:
			return "%s: %d hides and %d cowhides are %d hides: %s" % [file, hides, cows, hides + 3 * cows, w.ledger.get("hide", 0)]
		var bad := _problems(w)
		if bad != "":
			return file + ": " + bad
		if String(w.entities[int(person.id)].action.get("process", "")) != "tan_hide":
			return "the tanning under way is a hide's: %s" % [w.entities[int(person.id)].action]
		for s in w.structures:
			if int(s.id) == int(kept_in.id):
				if int(s.kept.get("%d:hide" % int(person.id), 0)) != 3:
					return "what was left in a store is theirs still: %s" % [s.kept]
				if s.storage.filter(func(st): return String(st.item) == "hide" and int(st.get("q", 0)) == 0 and not st.has("en")).size() != 1:
					return "one stack of hides: %s" % [s.storage]
		var it: Dictionary = w.entities[int(person.id)].ai.news[0]
		if int(it.w.get("hide", 0)) != 20 or it.w.has("cowhide"):
			return "a hide's price is a hide's: %s" % [it.w]
		if "cowhide" in JSON.stringify(Codec.to_dict(w, defs, "t")):
			return "nothing of it is left in the world"
		var d2: Dictionary = JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t")))
		var r2 := Codec.from_dict(d2, defs)
		if not d2.has("hide160") or r2.world == null or int(r2.world.ledger.get("hide", 0)) != hides + 3 * cows:
			return "written and read again, as many hides"
	var a: Dictionary = Store.atlas_from({"format": "x", "arrivals": {"1,0": [{"ents": [{"inventory": [{"item": "cowhide", "qty": 2.0, "spoil": 9.0}]}]}]}})
	var st: Dictionary = a.arrivals["1,0"][0].ents[0].inventory[0]
	if String(st.item) != "hide" or int(st.qty) != 6:
		return "one on the way between lands too: %s" % [st]
	return ""


func an_ordinary_hunter_gets_a_pelt() -> String:
	var d: Dictionary = defs.get_def("processes", "hunt_small_game")
	var f: Dictionary = d.finds[0]
	var at := []
	for lv in [0.0, 15.0, 30.0, 65.0]:
		at.append(Work.find_chance(defs, {"skills": {"hunting": lv}}, d, f))
	print("  a pelt a rabbit at hunting 0, 15, 30, and 65: %s" % [at.map(func(x): return "%.3f" % x)])
	if at[0] > 0.01:
		return "none at the start"
	if at[1] < 0.05 or at[1] > 0.15:
		return "one now and then at 15 (one in ten or so): %.3f" % at[1]
	if at[2] < 0.15 or at[3] < 0.35:
		return "more with practice: %.3f, %.3f" % [at[2], at[3]]
	return ""


## No pole, rope, or reeds put by, and no hides: the hunter cuts what a snare takes on the round, off the land.
func short_of_hides_they_set_snares() -> String:
	for short in [true, false]:
		var w := _world()
		_to(w, "summer", 5)
		_no(w, V, ["poles", "rope", "thatch", "snare", "hide", "rabbit_pelt"])
		w.structures = w.structures.filter(func(s): return not String(s.type) in ["snare_trap", "fish_trap"])
		w.index_structures(defs)
		if not short:
			_stock(w, V, "hide", int(defs.get_def("processes", "stitch_pelts").villagers_keep))
		var hunter = Places.members(w, V).filter(func(m): return m.id != w.pc)[0]
		hunter.skills["hunting"] = 10.0
		for i in 4:
			w.time += Clock.DAY
			Snares._lines(w, defs)
		var n := Snares.all(w).filter(func(s): return String(s.get("owner", "")) == V).size()
		if short and n != Snares.LINE_EACH:
			return "short of hides, a line of %d: %d" % [Snares.LINE_EACH, n]
		if not short and n != 0:
			return "with hides put by, only what the stores can make: %d" % n
		if short:
			var pe = w.entities[int(w.place_ids[V])]
			var took: Dictionary = pe.ai.get(Land.DAY_KEY, {})
			if not str(took).contains("cut_") :
				return "the pole and the reeds came off the land: %s" % [took]
		var bad := _problems(w)
		if bad != "":
			return bad
	return ""


# --- the oxcart -------------------------------------------------------------------------------

func an_oxcart_takes_hides() -> String:
	var ins := {}
	for i in defs.get_def("structures", "oxcart").build.inputs:
		ins[String(i.item)] = int(i.qty)
	if int(ins.get("hide", 0)) != 2 or not ins.has("poles") or not ins.has("thatch"):
		return "poles, reeds, and hides: %s" % ins
	return ""   # (a village wants one once the hides are in store, and builds it: check_haulage150)


func crafts_leave_a_carts_hides() -> String:
	var w := _world()
	_no(w, V, ["hide", "leather", "rabbit_pelt", "hide_purse", "hide_belt", "leather_belt"])
	var home := Places.area(w, V)
	var folk: Array = Places.members(w, V).filter(func(m): return m.id != w.pc)
	for m in folk:
		m.skills["crafting"] = 20.0
	_stock(w, V, "hide", 2)
	var free: Dictionary = HomeCrafts.want(w, defs, home, folk, Places.stock(w, defs, home))
	if free.is_empty() or not defs.get_def("processes", String(free.pid)).inputs.any(func(i): return String(i.item) == "hide"):
		return "with no cart planned they make something of a hide: %s" % free
	var c := home.get_center()
	w.plans.append({"id": w.next_id, "type": "oxcart", "pos": [c.x, c.y], "delivered": {}, "progress": 0.0, "by": folk[0].id})
	w.next_id += 1
	if HomeCrafts.hides_due(w, defs, home, V) != 2:
		return "a cart planned at home wants two: %d" % HomeCrafts.hides_due(w, defs, home)
	var held: Dictionary = HomeCrafts.want(w, defs, home, folk, Places.stock(w, defs, home))
	if not held.is_empty() and defs.get_def("processes", String(held.pid)).inputs.any(func(i): return String(i.item) == "hide"):
		return "the cart's hides are left: %s" % held
	return ""


## Six goats in a pen with grass for some: they are slaughtered till the rest have enough, not all of them.
func a_crowded_pen_is_thinned() -> String:
	var w := _world()
	_to(w, "summer", 1)
	_bare(w, V, FEED)
	_herd(w, V, "goat", 6)
	for d in 14:
		w.time += Clock.DAY
		_no(w, V, FEED)
		_day(w, V)
	var left := _of(w, V, "goat")
	print("  six goats in a pen with grass for fewer: %d left after two weeks" % left.size())
	if w.events.any(func(e): return e.kind == "livestock_starved"):
		return "none starves to death"
	if left.size() < 2 or left.size() > 5 or not left.all(func(a): return float(a.needs.food) >= 100.0):
		return "thinned till the grass does for the rest: %s" % [left.map(func(a): return a.needs.food)]
	return _problems(w)


# --- the winter's killing -----------------------------------------------------------------------

## Goats, sheep, and hens with nothing put by, as winter comes: down to a pair each, in the day step and by
## the hour, none of them before there is need.
func the_winters_killing() -> String:
	for tier in ["day", "hour"]:
		var w := _world()
		_to(w, "autumn", 1)
		_bare(w, V, FEED)
		_no_pens(w, V)
		for k in ["goat", "sheep", "hen"]:
			_herd(w, V, k, 6, 2)
		if Cattle.cull_target(w, defs, V, Livestock.owned(w, V)) != null:
			return "not while there is a season to get hay in"
		var hand = Places.members(w, V).filter(func(m): return m.id != w.pc)[0]
		hand.tier = 2
		for d in 13:
			w.time += Clock.DAY
			_no(w, V, FEED)
			if tier == "day":
				_day(w, V)
			else:
				for h in 5:
					var j: Dictionary = Livestock.next_job(w, defs, hand, Places.area(w, V), Places.store(w, defs, hand, Places.area(w, V)), null, "cull")
					if not j.is_empty():
						Livestock.tier2_tend(w, defs, hand, j, Places.area(w, V))
				for a in w.entities.values().filter(func(e): return e.kind == "animal" and not e.alive):   # (as the hour's own tidying does)
					Animals.remove(w, a)
		for k in ["goat", "sheep", "hen"]:
			if _of(w, V, k).size() != Cattle.BREEDERS:
				return "%s: %d %s left as winter begins, a pair to breed" % [tier, _of(w, V, k).size(), k]
		var ev: Array = _killed(w)
		if ev.size() != 12 or not ev.all(func(e): return int(e.data.get("winter", 0)) == 1):
			return "%s: twelve killed for the winter: %d" % [tier, ev.size()]
		var bad := _problems(w)
		if bad != "":
			return bad
	return ""


func enough_feed_and_none_are_killed() -> String:
	var w := _world()
	_to(w, "autumn", 12)
	_bare(w, V, FEED)
	_herd(w, V, "goat", 6)
	var pool: Dictionary = Livestock.feed_pools(w, defs, V).pools[0]
	var all := int(pool.want)
	_stock(w, V, "hay", all)
	if not Cattle.spare(w, defs, V).is_empty():
		return "hay for all of them, and all are kept: %s of %d hay" % [Cattle.spare(w, defs, V), all]
	_no(w, V, ["hay"])
	_stock(w, V, "hay", int(ceil(all * 4.0 / 6.0)))
	w.entities[int(w.place_ids[V])].ai.erase("spare")
	w.time += Clock.DAY   # (two days to go: two to kill)
	var over: Dictionary = Cattle.spare(w, defs, V)
	if int(over.get("goat", 0)) != 2:
		return "hay for four of six goats: two are past keeping: %s" % over
	return ""


func a_starving_beast_is_slaughtered_first() -> String:
	var w := _world()
	_to(w, "winter", 2)
	_bare(w, V, FEED)
	var goats := _herd(w, V, "goat", 2)
	if Cattle.cull_target(w, defs, V, goats) != null:
		return "a pair, not starving, is left"
	for g in goats:
		g.needs["food"] = 0.0
		g.ai["starving_since"] = w.time
	var got := _in(w, V, "raw_meat")
	_day(w, V)
	if _of(w, V, "goat").size() != 1 or _in(w, V, "raw_meat") <= got:
		return "starving, one is slaughtered for its meat: %d left" % _of(w, V, "goat").size()
	for d in 8:   # (one a day, and none left to starve to death)
		w.time += Clock.DAY
		_no(w, V, FEED)
		_day(w, V)
	if _killed(w).size() != 2 or w.events.any(func(e): return e.kind == "livestock_starved"):
		return "and the other before it starves"
	if not _killed(w).all(func(e): return int(e.data.get("starving", 0)) == 1):
		return "and it is told as that"
	if not "starving goat" in EventText.told(_killed(w)[0], w, defs):
		return EventText.told(_killed(w)[0], w, defs)
	# at the winter's end the last pair will see the grass: they are left
	var w2 := _world()
	_to(w2, "winter", 14)
	_bare(w2, V, FEED)
	var pair := _herd(w2, V, "goat", 2)
	for g in pair:
		g.needs["food"] = 0.0
		g.ai["starving_since"] = w2.time
	if Cattle.cull_target(w2, defs, V, pair) != null:
		return "the last pair, with the grass back before they'd die, is left to breed"
	return _problems(w)


## The designer: "Villagers in my village should follow the same rules everywhere else".
func the_players_village_too() -> String:
	var w := _world()
	_to(w, "autumn", 12)
	_bare(w, "homestead", FEED)
	_no_pens(w, "homestead")
	_herd(w, "homestead", "goat", 6)
	var pc = w.pc_entity()
	if Cattle.cull_target(w, defs, "homestead", Livestock.owned(w, "homestead")) == null:
		return "the same rule at the player's home"
	if not Cattle.cull_job(w, defs, pc, Livestock.owned(w, "homestead"), "homestead").is_empty():
		return "never the player's own work"
	var words := ChoreList.now(w, defs, "homestead").filter(func(c): return String(c.id) == "cull:goat")
	if words.is_empty() or not "winter" in String(words[0].text):
		return "the chore board says so: %s" % [words]
	print("  " + String(words[0].text))
	if Places.members(w, "homestead").all(func(m): return m.id == w.pc):
		return "someone lives with the player"
	var by := {}
	for d in 4:
		_day(w, "homestead")
		w.time += Clock.DAY
		_no(w, "homestead", FEED)
	for e in _killed(w):
		by[int(e.who[0])] = true
	if _of(w, "homestead", "goat").size() != 2 or by.has(w.pc):
		return "a housemate sees to it, a pair left: %d left, by %s" % [_of(w, "homestead", "goat").size(), by]
	print("  " + EventText.told(_killed(w)[0], w, defs))
	return _problems(w)


## The designer: "Noone ever slaughters cats or dogs", the player neither: there is no such work.
func pets_are_never_slaughtered() -> String:
	for k in defs.ids("animals"):
		if Pets.is_pet_kind(defs, k) and (Cattle.butchered(defs, k) or Livestock.process_for(defs, k, "slaughter") != ""):
			return "no way to slaughter a %s" % k
	if not Pets.is_pet_kind(defs, "cat") or not Pets.is_pet_kind(defs, "dog"):
		return "cats and dogs are pets"
	# were there ever a process for one, the rule still holds: it is the kind's own word that saves it
	var w := _world()
	_to(w, "winter", 2)
	_bare(w, V, FEED + ["raw_meat", "raw_fish", "dried_meat", "dried_fish", "cooked_meat", "cooked_fish", "smoked_meat", "smoked_fish"])
	var cats := _herd(w, V, "cat", 3)
	for c in cats:
		c.needs["food"] = 0.0
		c.ai["starving_since"] = w.time
	defs.by_kind.processes["slaughter_cat"] = {"id": "slaughter_cat", "kind": "craft", "skill": "animal_handling", "labour_minutes": 15, "inputs": [], "outputs": [], "animal_work": {"animal": "cat", "work": "slaughter"}}
	defs._order.processes = defs.listed("processes") + ["slaughter_cat"]
	Livestock._pf = {}
	if Livestock.process_for(defs, "cat", "slaughter") == "":
		return "(the made-up process is found)"
	var hit = Cattle.cull_target(w, defs, V, cats)
	defs.by_kind.processes.erase("slaughter_cat")
	defs._order.processes = defs.listed("processes").filter(func(x): return x != "slaughter_cat")
	Livestock._pf = {}
	if hit != null:
		return "starving in the hungriest winter, a cat is left alone"
	# nor is one on a rope, in the shafts, driven, or sitting on eggs
	var goats := _herd(w, V, "goat", 4)
	for i in 4:
		goats[i].needs["food"] = 0.0
		goats[i].ai["starving_since"] = w.time
		goats[i].ai[["led_by", "hitched", "driven", "sitting"][i]] = 1
	if Cattle.cull_target(w, defs, V, goats) != null:
		return "one led, hitched, driven, or sitting is left"
	return ""


## "Stray cats and dogs are subject to the food chain same as other animals": nobody's, they grow hungry by
## the minute, and a hungry wolf goes for one; so does it for a dog at its keeper's heel.
# --- stray_walks_off -------------------------------------------------------------------------------

## Open ground `n` tiles from the player, well out of every village.
func _wilds(w: World, n := 60) -> Vector2i:
	for r in range(n, n + 60):
		for p in [w.map.spawn + Vector2i(r, 0), w.map.spawn + Vector2i(-r, 0), w.map.spawn + Vector2i(0, r), w.map.spawn + Vector2i(0, -r)]:
			if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and not Feral.near_a_place(w, p, 14) and Places.free_beside(w, Rect2i(p, Vector2i.ONE), p).x >= 0:
				return p
	return Vector2i(-1, -1)


func _none_wild(w: World) -> void:
	for id in w.entity_ids().duplicate():
		if Feral.is_feral(w.entities[id]) or w.entities[id].animal == "wolf":
			Animals.remove(w, w.entities[id])


## Nights go by until one of `beasts` has strayed: that one, or null.
func _until_strayed(w: World, beasts: Array, nights := 60):
	for i in nights:
		w.time += Clock.DAY
		Livestock.day_change(w, defs)
		for a in beasts:
			if not w.entities.has(a.id):
				return null
			if a.owner == -1:
				return a
	return null


## The designer: "have the cow physically wander off and have me tame it again. Presumably that cow is now
## just lost to the void".
func a_stray_walks_off_and_is_tamed_again() -> String:
	var w := _world()
	_to(w, "summer", 3, 12)
	_none_wild(w)
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var at := _wilds(w)
	var cow = Livestock.keep(w, defs, "cow", home, at)
	cow.name = "Clover"   # (a name kept through it, as a named cat's is)
	cow.ai["named"] = 1
	var mean := Livestock.tame_chance(w, defs, pc, cow, false)
	if _until_strayed(w, [cow]) == null:
		return "a cow out in the wilds alone strays within sixty nights, and is still in the world"
	if not cow.alive or not Feral.is_feral(cow) or cow.name != "Clover" or not Livestock.keeperless(w, defs, cow):
		return "it is nobody's, and still Clover: %s owner %d" % [cow.name, cow.owner]
	var ground := Feral.centre(cow)
	if cow.pos != at or Combat.dist(ground, at) < 10:
		return "it sets out from where it was (%s, %s) for ground of its own (%s)" % [at, cow.pos, ground]
	var ev: Dictionary = w.events.filter(func(x): return x.kind == "strayed").back()
	var said := EventText.sentence(ev, w, defs)
	if not said.begins_with("Clover, ") or not "has strayed " in said or not "Tame it again" in said:
		return "the words: %s" % said
	if not HerdTales.unseen(w).any(func(r): return Vector2i(int(r[1]), int(r[2])) == ground):
		return "marked on the land map where it was going: %s" % [HerdTales.unseen(w)]
	pc.pos = at   # beside it, by day, with nothing it eats: it walks away, on its own feet
	for st in pc.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
		pc.inventory.erase(st)
	w.time = Clock.day(w.time) * Clock.DAY + 10 * Clock.HOUR
	Tiers.update(w, defs)
	var farthest := 0
	var most := 0
	for i in 90:
		var was: Vector2i = cow.pos
		w.time += 60
		Animals._think(w, defs, cow)
		if cow.pos != was:
			most = maxi(most, Combat.dist(was, cow.pos))
		farthest = maxi(farthest, Combat.dist(cow.pos, at))
	if farthest < 5 or most > 6:
		return "it walks off a few tiles a minute: %d tiles off in ninety minutes, at most %d at once" % [farthest, most]
	if Livestock.tame_chance(w, defs, pc, cow, false) < mean - 0.001:
		return "no warier than it was: %.2f, %.2f" % [mean, Livestock.tame_chance(w, defs, pc, cow, false)]
	pc.pos = Places.free_beside(w, Rect2i(cow.pos, Vector2i.ONE), cow.pos)
	if not cow in Livestock.strays_near(w, defs, pc, "cow"):
		return "beside it, it can be tamed"
	Livestock._lead_away(w, cow, home, defs)
	if Feral.is_feral(cow) or cow.ai.has("strayed") or cow.name != "Clover" or Livestock.place_of(w, cow) != home:
		return "tamed again, it is home's, and Clover: %s %s" % [cow.name, cow.ai]
	print("   %s; %d tiles off in ninety minutes" % [said, farthest])
	return _problems(w)


## "I've been standing here next to these cows for like 9 hours": not while someone of its household is by.
func none_strays_from_beside_its_keeper() -> String:
	var w := _world()
	_none_wild(w)
	var pc = w.pc_entity()
	var at := _wilds(w)
	var cow = Livestock.keep(w, defs, "cow", Places.home_id(w, pc), at)
	pc.pos = at + Vector2i(5, 0)
	for i in 60:
		w.time += Clock.DAY
		cow.needs["food"] = 100.0
		Livestock.day_change(w, defs)
		if not w.entities.has(cow.id) or cow.owner < 0:
			return "with its keeper five tiles off it strayed on night %d" % (i + 1)
	pc.pos = at + Vector2i(12, 0)
	return "" if _until_strayed(w, [cow]) != null else "with them twelve tiles off it may stray"


func two_that_stray_go_together() -> String:
	var w := _world()
	_to(w, "summer", 3, 12)
	_none_wild(w)
	var home := Places.home_id(w, w.pc_entity())
	var at := _wilds(w)
	var one = Livestock.keep(w, defs, "sheep", home, at)
	var two = Livestock.keep(w, defs, "sheep", home, at + Vector2i(1, 0))
	Livestock._stray(w, defs, one)
	Livestock._stray(w, defs, two)
	if one.ai.herd != two.ai.herd or Feral.centre(one) != Feral.centre(two):
		return "two from one spot make one herd: %s, %s" % [one.ai, two.ai]
	var hen = Livestock.keep(w, defs, "hen", home, at)
	Livestock._stray(w, defs, hen)
	if not HerdTales.unseen(w).any(func(r): return String(r[3]) == "hen"):
		return "a hen of yours is marked too: %s" % [HerdTales.unseen(w)]
	for id in [one.id, two.id]:   # a lone one is no herd, or no other of its kind would ever come
		if w.entities[id].ai.get("strayed") != home:
			return "each knows where it was kept"
	return _problems(w)


## A village's own strays, by the same rules: nobody's, and fetched home by a household with a pen.
func villagers_fetch_a_stray_back() -> String:
	var w := _world()
	_to(w, "summer", 3, 12)
	_none_wild(w)
	var area := Places.area(w, V)
	_bare(w, V, [])
	var pen = Livestock.nearest_pen(w, defs, area, area.get_center())
	if pen == null:
		return "setup: a pen at %s" % V
	var at := Vector2i(-1, -1)
	for r in range(12, 30):
		for p in [Vector2i(area.end.x + r, area.get_center().y), Vector2i(area.position.x - r, area.get_center().y), Vector2i(area.get_center().x, area.end.y + r), Vector2i(area.get_center().x, area.position.y - r)]:
			if at.x < 0 and w.map.in_bounds(p) and w.map.walkable(p) and not Feral.near_a_place(w, p, 10):
				at = p
	Places.members(w, V)[0].skills["animal_handling"] = 6.0   # (someone there who keeps beasts)
	var goat = Livestock.keep(w, defs, "goat", V, at)
	var left = _until_strayed(w, [goat], 40)
	var tamed := func(): return w.events.any(func(x): return x.kind == "tamed_animal" and x.who.has(goat.id))
	if left == null and not tamed.call():
		return "a village's goat out loose strays too"
	for i in 60:
		if tamed.call():
			break
		w.time += Clock.DAY
		Livestock.claim_strays(w, defs, false)
	if not tamed.call() or goat.owner < 0 or not w.entities.has(goat.id):
		return "a household with a pen fetches it in: owner %d" % goat.owner
	print("   strayed from %s, and taken in by %s" % [V, Livestock.place_of(w, goat)])
	return _problems(w)


func strays_are_in_the_food_chain() -> String:
	var w := _world()
	_to(w, "autumn", 3, 12)
	var pc = w.pc_entity()
	var at := Vector2i(-1, -1)
	for r in range(40, 90):
		for p in [pc.pos + Vector2i(r, 0), pc.pos + Vector2i(-r, 0), pc.pos + Vector2i(0, r), pc.pos + Vector2i(0, -r)]:
			if w.map.in_bounds(p) and w.map.walkable(p) and w.map.place_at(p).is_empty() and w.warmth_at(p) <= 0.0 and Places.free_beside(w, Rect2i(p, Vector2i.ONE), p).x >= 0:
				at = p
				break
		if at.x >= 0:
			break
	pc.pos = at + Vector2i.ZERO
	for id in w.entity_ids().duplicate():
		if w.entities[id].kind == "animal":
			Animals.remove(w, w.entities[id])
	Tiers.update(w, defs)
	for kind in ["cat", "dog"]:
		var stray = Animals.spawn_at(w, defs, kind, Places.free_beside(w, Rect2i(at, Vector2i.ONE), at))
		stray.owner = -1
		stray.tier = 1
		stray.needs["food"] = 80.0
		for i in 30:
			w.time += 60
			Animals._think(w, defs, stray)
		if float(stray.needs.food) >= 80.0:
			return "a stray %s grows hungry: %.2f" % [kind, float(stray.needs.food)]
		var wolf = Animals.spawn_at(w, defs, "wolf", stray.pos + Vector2i(2, 0))
		wolf.tier = 1
		pc.pos = at + Vector2i(40, 0) if w.map.in_bounds(at + Vector2i(40, 0)) else at - Vector2i(40, 0)
		var prey = Animals._nearest_prey(w, defs, wolf, 6)
		pc.pos = at
		if prey == null or prey.id != stray.id:
			return "a wolf goes for a stray %s" % kind
		stray.owner = -1
		stray.persistent = true
		stray.ai["with"] = pc.id   # (following someone)
		if Combat.safe_livestock(w, defs, stray):
			return "one at its keeper's heel is no safer in the open"
		Animals.remove(w, stray)
		Animals.remove(w, wolf)
	return ""


# --- word of the herds --------------------------------------------------------------------------

## A feral herd of `n` cows with its ground at `at`.
func _ferals(w: World, at: Vector2i, n: int) -> Array:
	var out := []
	var hid := -1
	for i in n:
		var e = Feral._feral_at(w, defs, "cow", at, at, hid)
		hid = int(e.ai.herd)
		out.append(e)
	return out


func _no_ferals(w: World) -> void:
	for id in w.entity_ids().duplicate():
		if Feral.is_feral(w.entities[id]):
			Animals.remove(w, w.entities[id])


func _open_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for r in range(d, d + 30):
		for v in [Vector2i(r, 0), Vector2i(0, r), Vector2i(-r, 0), Vector2i(0, -r), Vector2i(r, r), Vector2i(-r, r)]:
			var p: Vector2i = from + v
			if w.map.in_bounds(p) and w.map.walkable(p) and w.map.place_at(p).is_empty():
				return p
	return Vector2i(-1, -1)


func _said(w: World) -> Array:
	return w.pc_entity().ai.get("news", []).filter(func(it): return String(it.k) == "herd")


func herds_are_told_of() -> String:
	var w := _world()
	_no_ferals(w)
	var c := Places.area(w, V).get_center()
	var at := _open_at(w, c, 50)
	var herd := _ferals(w, at, 4)
	_hens(w, at)
	for id in w.entity_ids():
		if w.entities[id].kind == "person":
			w.entities[id].ai.erase("news")
	for d in HerdTales.SEEN_EVERY:
		load("res://sim/systems/tales.gd").rumours(w, defs)   # (as News.day asks it, once a day)
		w.time += Clock.DAY
	var teller = Places.members(w, V).filter(func(m): return m.id != w.pc)[0]
	var known: Array = teller.ai.get("news", []).filter(func(it): return String(it.k) == "herd")
	if known.size() != 1 or String(known[0].s) != "cow" or int(known[0].n) != 4 or int(known[0].x) != at.x:
		return "the village nearest knows of the cows (and brings no word of hens): %s" % [known]
	for id in w.entity_ids():   # only by being told
		var e = w.entities[id]
		if e.kind == "person" and Places.home_id(w, e) != V and Places.area(w, Places.home_id(w, e)).size != Vector2i.ZERO \
				and (Places.area(w, Places.home_id(w, e)).get_center() - at).length() > Explore.RUMOUR_WITHIN + 20 and e.ai.get("news", []).any(func(it): return String(it.k) == "herd"):
			return "nobody far off knows of it yet"
	var pc = w.pc_entity()
	pc.ai["news"] = []
	w.entities[w.homestead].ai.erase(HerdTales.HEARD)
	w.time += 2 * Clock.DAY
	News.tell(w, defs, teller, pc, 24)
	var marks: Array = HerdTales.unseen(w)
	if _said(w).size() != 1 or marks.size() != 1 or int(marks[0][1]) != at.x or int(marks[0][2]) != at.y:
		return "told, the player's map marks it: %s" % [marks]
	var words := NewsText.words(w, defs, _said(w)[0], pc)
	print("  " + words)
	if not "Four feral cows" in words or not "days ago" in words:
		return "what, how many, and how long ago: " + words
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if HerdTales.unseen(r.world) != marks:
		return "kept in the save: %s" % [HerdTales.unseen(r.world)]
	w.time += (int(News.KEEP_DAYS.herd) + 1) * Clock.DAY
	if not HerdTales.unseen(w).is_empty():
		return "word too old to pass on is marked no longer"
	return "" if herd.size() == 4 else "four"


func _hens(w: World, at: Vector2i) -> void:
	var hid := -1
	for i in 3:
		hid = int(Feral._feral_at(w, defs, "hen", at + Vector2i(1, 0), at + Vector2i(1, 0), hid).ai.herd)


func a_herds_mark_goes_once_looked_for() -> String:
	var w := _world()
	_no_ferals(w)
	var pc = w.pc_entity()
	var at := _open_at(w, pc.pos, 40)
	var herd := _ferals(w, at, 3)
	var it := HerdTales.piece(w, "cow", int(herd[0].ai.herd), herd)
	News.learn(w, pc, it, Places.members(w, V)[0].id)
	Explore.reveal(w, defs, at, 12)   # (ground seen before the word came is no look at it)
	pc.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos - Vector2i(1, 0)
	Explore.look(w, defs)
	if HerdTales.unseen(w).size() != 1:
		return "marked until someone goes and looks: %s" % [HerdTales.unseen(w)]
	pc.pos = at
	Explore.look(w, defs)
	if not HerdTales.unseen(w).is_empty() or not _said(w).is_empty():
		return "looked into, the mark goes: %s" % [HerdTales.unseen(w)]
	if w.events.any(func(e): return e.kind == "herd_gone"):
		return "and with the cows there to see, nothing is said"
	News.learn(w, pc, it, Places.members(w, V)[0].id)
	if not HerdTales.unseen(w).is_empty():
		return "the same word told again marks nothing"
	return ""


func a_herd_that_moved() -> String:
	var w := _world()
	_no_ferals(w)
	var pc = w.pc_entity()
	var home: Vector2i = pc.pos
	var at := _open_at(w, home, 40)
	var herd := _ferals(w, at, 3)
	var teller: int = Places.members(w, V)[0].id
	News.learn(w, pc, HerdTales.piece(w, "cow", int(herd[0].ai.herd), herd), teller)
	var to := _open_at(w, at, 60)
	for a in herd:
		a.pos = to
		a.ai["range"] = [to.x, to.y]
	w.time += Clock.DAY
	pc.pos = at
	Explore.look(w, defs)
	var ev: Array = w.events.filter(func(e): return e.kind == "herd_gone")
	if ev.size() != 1 or not HerdTales.unseen(w).is_empty():
		return "gone on: told once, and the mark goes: %d" % ev.size()
	print("  " + EventText.told(ev[0], w, defs))
	w.time += Clock.HOUR
	News.learn(w, pc, HerdTales.piece(w, "cow", int(herd[0].ai.herd), herd), teller)
	var marks: Array = HerdTales.unseen(w)
	if marks.size() != 1 or int(marks[0][1]) != to.x:
		return "fresher word marks where they are now: %s" % [marks]
	return ""
