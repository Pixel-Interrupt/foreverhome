extends SceneTree
## 0.45 "the homestead": hospitality (beds, stores and wells left open to travellers), help
## offers that name the job and the place (and a flag on it, and the chore board), pens side
## by side as one, villagers bringing materials to plans, rain watering the fields, and the
## handcart's weight bonus applied before the pack is weighed. tests/test_home045.py runs it.
##   godot --headless --path game --script res://tools/check_home045.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Claims := preload("res://sim/systems/claims.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Building := preload("res://sim/systems/building.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Hospitality := preload("res://sim/systems/hospitality.gd")
const Far := preload("res://sim/systems/far.gd")
const Work := preload("res://sim/systems/work.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Chores := preload("res://view/chores.gd")
const TileArt := preload("res://view/tile_art.gd")

const EXPORTS := "user://playtest/ex044/"
const HUT2_AT := Vector2i(54, 120)

var defs: Defs


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact tending days
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in [
			# 1. hospitality
			"settings_are_off_and_saved_on_the_structure", "only_your_own_home_opens", "a_traveller_sleeps_in_a_hut_left_open",
			"no_bed_without_the_setting", "a_trader_sleeps_there_near_and_away_and_takes_it_home", "a_guest_eats_from_the_shared_store_only",
			"a_guest_draws_at_a_shared_well", "hospitality_is_capped_a_day",
			# 2-3. help offers that name the job and the place; the flag; the chore board
			"a_help_offer_names_the_job_and_the_place", "no_sowing_offer_without_seed_the_player_could_have",
			"a_promise_shows_on_the_board_and_is_kept_by_the_work", "a_plan_help_offer_only_when_the_player_could_help",
			# 4. pens
			"adjacent_pens_are_one", "playtest_pens_are_joined",
			# 5. plans
			"a_plan_just_outside_home_is_the_households", "materials_come_from_any_store_at_home",
			"nobody_is_set_on_a_material_they_cannot_get", "a_full_pack_is_put_away_to_gather", "playtest_granary_is_supplied", "a_granary_on_the_outskirts_is_a_home_store",
			# 6. rain
			"rain_waters_the_fields", "rain_does_not_weed", "snow_and_drought_do_not",
			# 7. the handcart
			"a_full_pack_takes_the_handcart"]:
		var args := OS.get_cmdline_user_args()
		if args.has("--only") and not name in args:
			continue   # (-- --only <name> ...: just those)
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

## The homestead with Orrin and Bree moved in, at `hour` on a spring day, and a second
## (empty) hut beside the first.
func _home(hour := 10, day := 3) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true, {"founds": true})   # (0.97: hospitality is the head's to set: the player founded home here)
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}   # no passer-by
	w.time = day * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	for n in ["Orrin", "Bree"]:
		Moving.move(w, defs, _who(w, n), "homestead", "a check")
		_who(w, n).pos = Places.area(w, "homestead").get_center() + Vector2i(1, 2)
		_who(w, n).tier = 1
	w.add_structure(defs, "hut", HUT2_AT, 10.0)
	for p in _villagers(w):
		for id in defs.ids("needs"):
			p.needs[id] = 95.0
	w.far = {}
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _villagers(w: World) -> Array:
	return ["Hale", "Tamsin", "Orrin", "Bree"].map(func(n): return _who(w, n)).filter(func(e): return e != null)


func _hut(w: World, at: Vector2i) -> Dictionary:
	for s in w.structures:
		if s.type == "hut" and s.pos[0] == at.x and s.pos[1] == at.y:
			return s
	return {}


func _first_hut(w: World) -> Dictionary:
	return _hut(w, Vector2i(46, 124))


func _rect(s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


## A traveller with no home: a wanderer stopping at the homestead, tired at nightfall.
func _traveller(w: World, at: Vector2i, rest := 40.0) -> Entity:
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.persistent = false
	e.name = "Floris"
	e.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		e.needs[n] = 95.0
	e.needs["rest"] = rest
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	e.pos = at
	e.tier = 1
	var area := Places.area(w, "homestead")
	e.ai["visit"] = [area.position.x, area.position.y, area.size.x, area.size.y]
	w.add(e)
	return e


func _events(w: World, kind: String, from := 0) -> Array:
	return w.events.slice(from).filter(func(e): return e.kind == kind)


func _run(w: World, seconds: int, keep_pc := true) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		if keep_pc:
			for id in defs.ids("needs"):
				pc.needs[id] = 100.0
		seconds -= s


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _save_text(w: World) -> String:
	var d := Codec.to_dict(w, defs, "0.45.0")
	d.erase("saved_at_utc")
	return JSON.stringify(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "0.45.0"))), defs)
	return r.world


func _export(name: String) -> World:
	var path := EXPORTS + name
	if not FileAccess.file_exists(path):
		return null
	var r := Store.read_world_file(path, defs)
	var w = r.world
	if w != null:
		w._defs = defs
	return w


# --- 1. hospitality ----------------------------------------------------------------------------

func settings_are_off_and_saved_on_the_structure() -> String:
	var w := _home()
	var hut := _first_hut(w)
	for k in Hospitality.KEYS:
		if hut.has(k):
			return "a hut is shut to travellers until the player opens it: %s" % [hut]
	if Hospitality.keys_for(defs, hut) != ["guests", "share_food"]:
		return "a hut has beds and a store: %s" % [Hospitality.keys_for(defs, hut)]
	var pc := w.pc_entity()
	if Commands.apply(w, defs, {"type": "set_open", "structure": int(hut.id), "key": "guests", "on": true}) != "":
		return "the player opens their own hut"
	if Commands.apply(w, defs, {"type": "set_open", "structure": int(hut.id), "key": "share_food", "on": true}) != "":
		return "and its store"
	if Commands.apply(w, defs, {"type": "set_open", "structure": int(hut.id), "key": "share_water", "on": true}) == "":
		return "a hut is no well"
	var text := _save_text(w)
	var w2 := _reload(w)
	var hut2 := _first_hut(w2)
	if int(hut2.get("guests", 0)) != 1 or int(hut2.get("share_food", 0)) != 1:
		return "the settings ride on the structure through a save: %s" % [hut2]
	if _save_text(w2) != text:
		return "a reloaded world writes the same form"
	Commands.apply(w2, defs, {"type": "set_open", "structure": int(hut2.id), "key": "guests", "on": false})
	if hut2.has("guests") or not hut2.has("share_food"):
		return "each setting on its own: %s" % [hut2]
	return ""


func only_your_own_home_opens() -> String:
	var w := _home()
	var theirs = null
	var bf := Places.area(w, "brackenford")
	for s in w.structures:
		if s.type == "hut" and bf.has_point(Vector2i(s.pos[0], s.pos[1])):
			theirs = s
			break
	if Commands.apply(w, defs, {"type": "set_open", "structure": int(theirs.id), "key": "guests", "on": true}) == "" or theirs.has("guests"):
		return "Brackenford's huts aren't the player's to open"
	return ""


func a_traveller_sleeps_in_a_hut_left_open() -> String:
	var w := _home(20)
	var pc := w.pc_entity()
	var hut2 := _hut(w, HUT2_AT)
	Commands.apply(w, defs, {"type": "set_open", "structure": int(hut2.id), "key": "guests", "on": true})
	var e := _traveller(w, Places.area(w, "homestead").get_center() + Vector2i(-3, 3))
	var before := Social.opinion(w, e.id, pc.id)
	var from := w.events.size()
	_run(w, 4 * Clock.HOUR)
	if e.action == null or e.action.type != "sleep" or not _rect(hut2).has_point(e.pos):
		return "the tired traveller sleeps in the open hut: at %s doing %s" % [e.pos, e.action]
	var hosted := _events(w, "hosted", from)
	if hosted.size() != 1 or String(hosted[0].data.what) != "bed" or not hosted[0].who.has(pc.id):
		return "a night under the roof is recorded once: %s" % [hosted]
	if Social.opinion(w, e.id, pc.id) < before + Hospitality.BED_REGARD - 0.51:   # (less the night's drift)
		return "the traveller warms to the player for it: %s -> %s" % [before, Social.opinion(w, e.id, pc.id)]
	if Social.opinion(w, e.id, _who(w, "Hale").id) <= Social.opinion(w, e.id, -999):
		return "and to the household"
	if not Hospitality.guests_here(w, defs, hut2).contains("Floris"):
		return "the hut's sheet says who is staying: %s" % Hospitality.guests_here(w, defs, hut2)
	return _problems(w)


func no_bed_without_the_setting() -> String:
	var w := _home(20)
	var e := _traveller(w, Places.area(w, "homestead").get_center() + Vector2i(-3, 3))
	var from := w.events.size()
	_run(w, 4 * Clock.HOUR)
	for s in w.structures:
		if int(defs.get_def("structures", s.type).get("capacity", 0)) > 0 and _rect(s).has_point(e.pos):
			return "a hut nobody opened isn't slept in by a stranger: %s in a %s" % [e.pos, s.type]
	if not _events(w, "hosted", from).is_empty():
		return "nothing given, nothing recorded"
	return ""


## A trader of a far place, stopping at the homestead for the night: in the bubble (the
## player at home) and away (the player in Brackenford), they sleep in the hut left open;
## on leaving, the place's standing is what they came to think of the player.
func a_trader_sleeps_there_near_and_away_and_takes_it_home() -> String:
	for away in [false, true]:
		var w := _home(19)
		var pc := w.pc_entity()
		Far.ensure(w, defs)
		var hut2 := _hut(w, HUT2_AT)
		Commands.apply(w, defs, {"type": "set_open", "structure": int(hut2.id), "key": "guests", "on": true})
		var p = w.far.places[0]
		p["people"] = maxi(4, int(p.get("people", 4)))
		Far._arrive(w, defs, p)
		var tr = Far.trader(w)
		if tr == null:
			return "a trader came"
		var stops: Array = tr.ai.trader.stops
		var at := stops.find("homestead")
		if at < 0:
			return "the trader's round ends at the player's home: %s" % [stops]
		tr.ai.trader.at = at
		tr.pos = Places.area(w, "homestead").get_center() + Vector2i(-4, 4)
		Far._reach(w, defs, tr)
		tr.needs["rest"] = 50.0
		if away:
			pc.pos = Places.area(w, "brackenford").get_center()
		var from := w.events.size()
		var before := Social.opinion(w, tr.id, pc.id)
		var slept_in := false
		var seen := []
		for i in 14:   # (a trader who has slept enough is up and about before dawn: look every half hour)
			_run(w, 30 * Clock.MINUTE)
			seen.append([tr.pos, tr.action.type if tr.action != null else "-"])
			if tr.action != null and tr.action.type == "sleep" and _rect(hut2).has_point(tr.pos):
				slept_in = true
			if i == 1 and away and tr.tier != 2:
				return "with the player away, the trader is in the settlement tier"
		if not slept_in:
			return "the trader (%s) sleeps in the open hut: %s" % ["away" if away else "near", seen]
		if _events(w, "hosted", from).filter(func(ev): return String(ev.data.what) == "bed").size() != 1:
			return "a night recorded (%s)" % ("away" if away else "near")
		var after := Social.opinion(w, tr.id, pc.id)
		if after < before + Hospitality.BED_REGARD - 0.51:
			return "the trader warms to the player: %s -> %s" % [before, after]
		if not away:
			continue
		# On to the gate and gone: the far place thinks of the player what the trader did.
		pc.pos = Places.area(w, "homestead").get_center()
		var place_id := int(tr.ai.trader.from)
		for i in 200:
			_run(w, Clock.HOUR)
			if Far.trader(w) == null:
				break
		if Far.trader(w) != null:
			return "the trader goes home in the end"
		var fp = Far.place_by_id(w, place_id)
		if int(fp.get("regard", 0)) < roundi(Hospitality.BED_REGARD) - 1:
			return "the trader's home thinks the better of the player: regard %s" % [fp.get("regard", 0)]
		var msg := _problems(w)
		if msg != "":
			return msg
	return ""


func a_guest_eats_from_the_shared_store_only() -> String:
	var w := _home(11)
	var pc := w.pc_entity()
	var hut := _first_hut(w)
	var hut2 := _hut(w, HUT2_AT)
	for st in hut.storage.duplicate():   # the hut's own food out of the way (through the ledger)
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(st.item, -int(st.qty))
			hut.storage.erase(st)
	Inventory.add(hut.storage, "dried_meat", 10)   # the good food: kept
	w.ledger_change("dried_meat", 10)
	Inventory.add(hut2.storage, "berries", 80)     # shared
	w.ledger_change("berries", 80)
	Commands.apply(w, defs, {"type": "set_open", "structure": int(hut2.id), "key": "share_food", "on": true})
	var e := _traveller(w, Vector2i(int(hut2.pos[0]), int(hut2.pos[1])) + Vector2i(-2, 4), 95.0)
	Inventory.add(e.inventory, "dried_berries", 6)   # road rations of their own
	w.ledger_change("dried_berries", 6)
	e.needs["food"] = 45.0
	var before := Social.opinion(w, e.id, pc.id)
	var from := w.events.size()
	_run(w, 2 * Clock.HOUR)
	if Inventory.count(hut.storage, "dried_meat") != 10:
		return "the store not shared is the household's: %d dried meat left" % Inventory.count(hut.storage, "dried_meat")
	if Inventory.count(hut2.storage, "berries") >= 80:
		return "the hungry guest ate from the shared store"
	if Inventory.count(e.inventory, "dried_berries") != 6:
		return "before their own road rations"
	var hosted := _events(w, "hosted", from).filter(func(ev): return String(ev.data.what) == "food")
	if hosted.is_empty() or Social.opinion(w, e.id, pc.id) <= before:
		return "a meal given is a kindness: %s, regard %s -> %s" % [hosted, before, Social.opinion(w, e.id, pc.id)]
	# The theft guard stands for the other store: a guest's take from it is refused.
	e.pos = Places.beside(w, defs, hut, e.pos)
	e.needs["food"] = 40.0
	var why := Commands.apply(w, defs, {"type": "take", "item": "dried_meat", "qty": 1, "who": e.id})
	if why == "" or Inventory.count(hut.storage, "dried_meat") != 10:
		return "taking from the store not shared is still stealing: %s" % why
	return _problems(w)


func a_guest_draws_at_a_shared_well() -> String:
	var w := _home(11)
	var pc := w.pc_entity()
	var well := w.add_structure(defs, "well", Vector2i(50, 133))
	if Hospitality.keys_for(defs, well) != ["share_water"]:
		return "a well's one setting is water: %s" % [Hospitality.keys_for(defs, well)]
	Commands.apply(w, defs, {"type": "set_open", "structure": int(well.id), "key": "share_water", "on": true})
	var e := _traveller(w, Vector2i(47, 137), 95.0)
	e.needs["water"] = 40.0
	var from := w.events.size()
	_run(w, Clock.HOUR)
	var drank := _events(w, "satisfied", from).filter(func(ev): return ev.who[0] == e.id and String(ev.data.get("from", "")) == "well")
	if drank.is_empty():
		return "the thirsty guest drinks at the well left open: %s" % [_events(w, "satisfied", from).filter(func(ev): return ev.who[0] == e.id)]
	if _events(w, "hosted", from).filter(func(ev): return String(ev.data.what) == "water").is_empty():
		return "and it's remembered"
	return _problems(w)


func hospitality_is_capped_a_day() -> String:
	var w := _home(11)
	var pc := w.pc_entity()
	var e := _traveller(w, Vector2i(47, 137), 95.0)
	var before := Social.opinion(w, e.id, pc.id)
	for i in 10:
		Hospitality.credit(w, defs, e, "homestead", "food")
	Hospitality.credit(w, defs, e, "homestead", "bed")
	if absf(Social.opinion(w, e.id, pc.id) - before - Hospitality.DAY_CAP) > 0.01:
		return "a day's hospitality is worth %s at most: %s" % [Hospitality.DAY_CAP, Social.opinion(w, e.id, pc.id) - before]
	w.time += Clock.DAY
	if Hospitality.credit(w, defs, e, "homestead", "bed") <= 0.0:
		return "a new day, a new night's welcome"
	return ""


# --- 2-3. help offers ----------------------------------------------------------------------------

## Spring, two bare fields west and east of home, Bree sowing the west one.
func _fields(w: World) -> Array:
	var a := w.add_structure(defs, "field", Vector2i(41, 131))
	var b := w.add_structure(defs, "field", Vector2i(57, 131))
	return [a, b]


func a_help_offer_names_the_job_and_the_place() -> String:
	var w := _home(10)
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = 60.0
	bree.pos = pc.pos + Vector2i(1, 0)
	# A field planned west of home that Bree is digging: "digging the new field west of home".
	Building.place(w, defs, "field", Vector2i(41, 131), bree.id)
	var plan: Dictionary = w.plans[-1]
	Claims.take(w, bree, {"name": "build", "plan": plan.id, "claim": "plan:%d" % int(plan.id)})
	var offers := Offers.candidates(w, defs, bree).filter(func(o): return String(o.what) == "help_me")
	if offers.is_empty() or int(offers[0].get("plan", -1)) != int(plan.id):
		return "Bree, digging a field, asks for a hand with it: %s" % [offers]
	var o: Dictionary = offers[0].duplicate()
	o["from"] = bree.id
	var words := Offers.words(w, defs, o)
	if not words.contains("digging the new field") or not words.contains("west of home"):
		return "the offer says what and where: %s" % words
	# Sowing one of two bare fields: the other is the one to help with, by number and bearing.
	var x := _home(10)
	pc = x.pc_entity()
	bree = _who(x, "Bree")
	x.opinions[Vector2i(bree.id, pc.id)] = 60.0
	bree.pos = pc.pos + Vector2i(1, 0)
	var fs := _fields(x)
	Inventory.add(Places.store(x, defs, pc, Places.home_area(x, pc)).storage, "barley_seed", 8)
	x.ledger_change("barley_seed", 8)
	Claims.take(x, bree, {"name": "farm", "job": {"pid": "sow_barley", "field": int(fs[0].id), "claim": "field:%d" % int(fs[0].id)}})
	offers = Offers.candidates(x, defs, bree).filter(func(o): return String(o.what) == "help_me")
	if offers.is_empty() or int(offers[0].get("field", -1)) != int(fs[1].id) or String(offers[0].get("work", "")) != "sow":
		return "Bree, sowing the west field, asks for a hand sowing the east one: %s" % [offers]
	o = offers[0].duplicate()
	o["from"] = bree.id
	words = Offers.words(x, defs, o)
	if not words.contains("sowing") or not words.contains("east of home") or not words.contains("Field"):
		return "the offer names the work and the field: %s" % words
	return ""


func no_sowing_offer_without_seed_the_player_could_have() -> String:
	var w := _home(10)
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = 60.0
	bree.pos = pc.pos + Vector2i(1, 0)
	var fs := _fields(w)
	for s in Places.stores(w, defs, Places.home_area(w, pc)):
		for st in s.storage.duplicate():
			if "seed" in defs.get_def("items", st.item).get("tags", []) or String(st.item).ends_with("_seed"):
				w.ledger_change(st.item, -int(st.qty))
				s.storage.erase(st)
	for st in pc.inventory.duplicate():
		if String(st.item).ends_with("_seed"):
			w.ledger_change(st.item, -int(st.qty))
			pc.inventory.erase(st)
	var sow := defs.get_def("processes", "sow_barley")
	var one: int = int(sow.inputs[0].qty)
	Inventory.add(bree.inventory, "barley_seed", one)   # the only seed left, and only enough for hers
	w.ledger_change("barley_seed", one)
	Claims.take(w, bree, {"name": "farm", "job": {"pid": "sow_barley", "field": int(fs[0].id), "claim": "field:%d" % int(fs[0].id)}})
	var sowing := func(): return Offers.candidates(w, defs, bree).filter(func(o): return String(o.get("work", "")) == "sow")
	if not sowing.call().is_empty():
		return "Bree holds the only seed: no offer to help her sow (%s)" % [sowing.call()]
	Inventory.add(bree.inventory, "barley_seed", one)   # enough for two sowings: she shares it
	w.ledger_change("barley_seed", one)
	var offers: Array = sowing.call()
	if offers.is_empty() or not offers[0].has("share"):
		return "with seed for two, Bree offers and hands over the seed: %s" % [offers]
	Offers.make(w, defs, bree, offers[0])
	Commands.apply(w, defs, {"type": "answer", "accept": true})
	if Inventory.count(pc.inventory, "barley_seed") != one or Inventory.count(bree.inventory, "barley_seed") != one:
		return "accepting, the player is handed a sowing's seed: %d" % Inventory.count(pc.inventory, "barley_seed")
	return _problems(w)


func a_promise_shows_on_the_board_and_is_kept_by_the_work() -> String:
	var w := _home(10)
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = 60.0
	bree.pos = pc.pos + Vector2i(1, 0)
	var fs := _fields(w)
	Inventory.add(pc.inventory, "barley_seed", 8)
	w.ledger_change("barley_seed", 8)
	Claims.take(w, bree, {"name": "farm", "job": {"pid": "sow_barley", "field": int(fs[0].id), "claim": "field:%d" % int(fs[0].id)}})
	var offers := Offers.candidates(w, defs, bree).filter(func(o): return String(o.what) == "help_me")
	if offers.is_empty():
		return "an offer to help sow"
	Offers.make(w, defs, bree, offers[0])
	Commands.apply(w, defs, {"type": "answer", "accept": true})
	var r := Offers.promise_rect(w, defs, pc)
	if r != _rect(fs[1]):
		return "the flag stands on the field promised: %s, the field %s" % [r, _rect(fs[1])]
	var line := ChoreList.promise_line(w, defs, "homestead")
	if not line.contains("Bree") or not line.contains("sowing") or not line.contains("east of home"):
		return "the chore board's Now says so: %s" % line
	var rows := Chores.rows(w, defs, "homestead")
	var at_now := -1
	for i in rows.size():
		if String(rows[i][1]) == line:
			at_now = i
	if at_now != 1:
		return "first under Now: %s" % [rows.slice(0, 3)]
	# Sowing it keeps the word.
	pc.pos = Places.beside(w, defs, fs[1], pc.pos)
	if Commands.apply(w, defs, {"type": "work", "process": "sow_barley", "repeat": false}) != "":
		return "the player can sow it"
	_run(w, 3 * Clock.HOUR)
	if pc.ai.has("promise") or Offers.promise_rect(w, defs, pc).size != Vector2i.ZERO:
		return "the field sown, the promise is kept and the flag gone: %s" % [pc.ai.get("promise")]
	if _events(w, "kept_word").filter(func(ev): return ev.who[0] == pc.id).is_empty():
		return "kept, and recorded"
	return _problems(w)


func a_plan_help_offer_only_when_the_player_could_help() -> String:
	var w := _home(10)
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = 60.0
	bree.pos = pc.pos + Vector2i(1, 0)
	w.time = 50 * Clock.DAY + 10 * Clock.HOUR   # winter: no thatch to be cut
	if Clock.season(w.time, defs.config.calendar) != "winter":
		return "the check wants a winter day"
	Building.place(w, defs, "lean_to", Vector2i(55, 133), bree.id)
	var plan: Dictionary = w.plans[-1]
	for inp in defs.get_def("structures", "lean_to").build.inputs:
		if String(inp.item) != "thatch":
			plan.delivered[inp.item] = int(inp.qty)
			w.ledger_change(inp.item, int(inp.qty))
	for s in Places.stores(w, defs, Places.home_area(w, pc)):
		var n := Inventory.count(s.storage, "thatch")
		if n > 0:
			Inventory.take(s.storage, "thatch", n)
			w.ledger_change("thatch", -n)
	var n2 := Inventory.count(pc.inventory, "thatch")
	if n2 > 0:
		Inventory.take(pc.inventory, "thatch", n2)
		w.ledger_change("thatch", -n2)
	if Offers.could_help(w, defs, pc, plan):
		return "a plan short of thatch in winter, with none to hand: the player can't help yet"
	if not Offers.candidates(w, defs, bree).filter(func(o): return String(o.what) == "help_me").is_empty():
		return "so nobody asks: %s" % [Offers.candidates(w, defs, bree)]
	Inventory.add(pc.inventory, "thatch", 10)
	w.ledger_change("thatch", 10)
	if not Offers.could_help(w, defs, pc, plan):
		return "carrying thatch, the player can"
	return ""


# --- 4. pens -------------------------------------------------------------------------------------

func adjacent_pens_are_one() -> String:
	var w := _home(10)
	var a := w.add_structure(defs, "pen", Vector2i(48, 132))
	var b := w.add_structure(defs, "pen", Vector2i(51, 132))   # side by side
	var c := w.add_structure(defs, "pen", Vector2i(54, 135))   # touching b only at a corner
	if Livestock.pen_group(w, defs, a).size() != 2 or not Livestock.pen_group(w, defs, a).has(b):
		return "two pens side by side are one: %s" % [Livestock.pen_group(w, defs, a).map(func(s): return s.id)]
	if Livestock.pen_group(w, defs, c).size() != 1:
		return "a pen meeting another only at a corner stands alone"
	if Livestock.pen_tiles(w, defs, b).size() != 18:
		return "the joined pen is eighteen tiles"
	var open := Livestock.open_edges(w, defs, a)
	if open != [["e", 0], ["e", 1], ["e", 2]] or Livestock.open_edges(w, defs, b) != [["w", 0], ["w", 1], ["w", 2]]:
		return "the hurdles between them are left out: %s / %s" % [open, Livestock.open_edges(w, defs, b)]
	# The picture: the east side of the first pen has no hurdle where it opens.
	var img: Image = TileArt.pen(defs.get_def("structures", "pen"), open).get_image()
	var full: Image = TileArt.structure(defs.get_def("structures", "pen")).get_image()
	if full.get_pixel(46, 24).a < 0.5 or img.get_pixel(46, 24).a > 0.1 or img.get_pixel(1, 24).a < 0.5:
		return "the drawn pen leaves its east hurdle out, and keeps the west one"
	# Goats penned in the first wander into the second.
	var goats := []
	for i in 3:
		goats.append(Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, a, Vector2i(48, 133))))
	var seen := {}
	for i in 240:
		Sim.run(w, defs, Clock.MINUTE)
		for g in goats:
			if Livestock.pen_at(w, defs, g.pos) == null:
				return "a goat left the joined pen: %s" % [g.pos]
			seen[Livestock.pen_at(w, defs, g.pos).id] = true
	if not seen.has(b.id):
		return "the goats roam the whole joined pen: %s" % [seen.keys()]
	# A worker beside the second pen reaches a goat standing in the first.
	var hale = _who(w, "Hale")
	var g0 = goats[0]
	g0.pos = Vector2i(48, 133)
	hale.pos = Vector2i(54, 133)
	if not Livestock.near(w, defs, hale, "goat").has(g0):
		return "from beside the joined pen, a goat anywhere in it is in reach"
	return _problems(w)


func playtest_pens_are_joined() -> String:
	var w := _export("foreverhome-2026-11-18-day130.json")
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	var pens := w.structures.filter(func(s): return s.type == "pen" and Places.area(w, "homestead").has_point(Vector2i(s.pos[0], s.pos[1])))
	if pens.size() != 2 or Livestock.pen_group(w, defs, pens[0]).size() != 2:
		return "The player's two pens at (48,135) and (51,135) are one: %s" % [pens.map(func(s): return s.pos)]
	return ""


# --- 5. plans ------------------------------------------------------------------------------------

func a_plan_just_outside_home_is_the_households() -> String:
	var w := _home(10)
	var hale = _who(w, "Hale")
	var home := Places.area(w, "homestead")
	Building.place(w, defs, "lean_to", Vector2i(home.position.x - 6, home.position.y + 12), hale.id)
	var plan: Dictionary = w.plans[-1]
	if home.has_point(Vector2i(plan.pos[0], plan.pos[1])) or not Building.of_home(w, plan, home):
		return "a plan six tiles west of home's edge is the household's"
	if not Priorities.of(w, defs, hale).has("plan"):
		return "and they want its materials: %s" % [Priorities.of(w, defs, hale).keys()]
	var f := w.add_structure(defs, "field", Vector2i(home.position.x - 2, home.position.y + 3))
	if not Farming.fields_in(w, defs, home).has(f):
		return "a field two tiles past home's edge is farmed from home"
	if Building.of_home(w, plan, Places.area(w, "brackenford")):
		return "but not Brackenford's"
	return ""


func materials_come_from_any_store_at_home() -> String:
	var w := _home(7)
	var pc := w.pc_entity()
	var hut2 := _hut(w, HUT2_AT)
	for it in ["poles", "thatch"]:
		Inventory.add(hut2.storage, it, 30)
		w.ledger_change(it, 30)
	Building.place(w, defs, "lean_to", Vector2i(55, 132), pc.id)
	var plan: Dictionary = w.plans[-1]
	_run(w, 10 * Clock.HOUR)
	if not Building.missing(defs, plan).is_empty() and Building.get_plan(w, int(plan.id)) != null:
		return "the household brings the lean-to's poles and thatch from the second hut's store: %s delivered" % [plan.delivered]
	return _problems(w)


func nobody_is_set_on_a_material_they_cannot_get() -> String:
	var w := _home(10)
	w.time = 50 * Clock.DAY + 10 * Clock.HOUR   # winter
	var hale = _who(w, "Hale")
	for s in Places.stores(w, defs, Places.area(w, "homestead")):
		var n := Inventory.count(s.storage, "thatch")
		if n > 0:
			Inventory.take(s.storage, "thatch", n)
			w.ledger_change("thatch", -n)
	if AI.can_supply(w, defs, hale, "thatch", Places.area(w, "homestead")):
		return "no thatch anywhere at home, and none to cut in winter: Hale can't bring any"
	if not AI.can_supply(w, defs, hale, "poles", Places.area(w, "homestead")):
		return "poles can be cut in any season"
	Building.place(w, defs, "lean_to", Vector2i(55, 132), hale.id)
	var plan: Dictionary = w.plans[-1]
	plan.delivered["poles"] = int(defs.get_def("structures", "lean_to").build.inputs.filter(func(i): return i.item == "poles")[0].qty)
	w.ledger_change("poles", int(plan.delivered.poles))
	for p in _villagers(w):
		var g := AI.choose(w, defs, p)
		if String(g.name) == "supply_plan":
			return "%s chose to bring thatch there's no way to get" % p.name
	return ""


func a_full_pack_is_put_away_to_gather() -> String:
	var w := _home(9)
	var hale = _who(w, "Hale")
	var home := Places.area(w, "homestead")
	Building.place(w, defs, "lean_to", Vector2i(55, 132), hale.id)
	var plan: Dictionary = w.plans[-1]
	Inventory.add(hale.inventory, "stone", int(Inventory.carry_limit(defs, hale) / float(defs.get_def("items", "stone").weight)))
	w.ledger_change("stone", Inventory.count(hale.inventory, "stone"))
	for s in Places.stores(w, defs, home):
		var n := Inventory.count(s.storage, "poles")
		if n > 0:
			Inventory.take(s.storage, "poles", n)
			w.ledger_change("poles", -n)
	if Inventory.room_for(defs, hale, "poles") >= 2:
		return "Hale's pack is full"
	AI._supply_plan(w, defs, hale, int(plan.id), "poles")
	if hale.action == null or not (String(hale.action.type) == "walk" or String(hale.action.type) == "store"):
		return "a pack too full to gather poles is emptied first: %s" % [hale.action]
	return ""


## The player's day-120 world, a granary planned where he put his (seven tiles west of the
## homestead's area: it never counted as home) and its materials in the other hut's store.
func playtest_granary_is_supplied() -> String:
	var w := _export("foreverhome-2026-11-18-day120.json")
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	# (0.48: the dead lying about home are buried first, as a day step would: their five graves
	# took most of the household's morning, and where the burial ground lies decided who was
	# free to carry. This is about the granary.)
	w.skipping = true
	load("res://sim/systems/graves.gd").day(w, defs)
	w.skipping = false
	var pc := w.pc_entity()
	if Building.place(w, defs, "granary", Vector2i(33, 133), pc.id) != "":
		return "the granary can be planned where the player had it"
	var plan: Dictionary = w.plans[-1]
	for s in w.structures:
		if int(s.id) == 143:
			for it in ["poles", "thatch", "stone"]:
				Inventory.add(s.storage, it, 30)
				w.ledger_change(it, 30)
	var t0: int = w.time
	var builders := {}
	for h in 30:   # (an hour at a time, as _run, noting who is at the building)
		_run(w, Clock.HOUR)
		for o in w.living_people():
			if o.kind == "person" and o.id != pc.id and o.action is Dictionary and String(o.action.get("type", "")) == "build":
				builders[o.id] = true
	var by := {}
	for ev in w.events.filter(func(ev): return ev.kind == "delivered" and int(ev.t) >= t0):   # (by time: the log is purged at day 120)
		by[ev.who[0]] = true
	var shared := by.duplicate()
	shared.merge(builders)
	print("  the player's granary: %s delivered by %d of the household, %d of them at the work; %.0f of %d hours built" % [plan.delivered, by.size(), shared.size(), plan.labour / 3600.0, int(defs.get_def("structures", "granary").build.labour_hours)])
	if not Building.missing(defs, plan).is_empty():
		return "the household brings the granary's materials within a day: %s" % [plan.delivered]
	# (0.49: was "more than one carries". Which of four happens to carry is chance (tier 3 moved
	# the draws and Maud brought all nine loads one evening while the others sowed and fished);
	# what matters is that it's the household's job, not one person's.)
	if by.is_empty() or shared.size() < 2:
		return "the household shares the granary: more than one of them carries or builds"
	return _problems(w)


## 0.45 (lead): once built, a granary on the outskirts (the player's, seven tiles west) is one of
## home's stores, and the barley goes to it.
func a_granary_on_the_outskirts_is_a_home_store() -> String:
	var w := _export("foreverhome-2026-11-18-day120.json")
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	var home := Places.area(w, "homestead")
	var at := Vector2i(33, 133)
	if home.has_point(at) or not Places.on_outskirts(w, home, at):
		return "set-up: (33,133) should be just outside the homestead"
	if Building.place(w, defs, "granary", at, w.pc).is_empty() == false:
		return "the granary can be planned there"
	var plan: Dictionary = w.plans[-1]
	var brought := {}
	for inp in defs.get_def("structures", "granary").build.inputs:   # all brought
		brought[String(inp.item)] = int(inp.qty)
		w.ledger_change(String(inp.item), int(inp.qty))
	plan["delivered"] = brought
	var hale = w.entities.values().filter(func(x): return x.kind == "person" and x.alive and x.name == "Hale")[0]
	var need_s := int(float(defs.get_def("structures", "granary").build.labour_hours) * 3600.0) * 4
	Building.add_labour(w, defs, hale, plan, need_s)
	var granary = null
	for s in w.structures:
		if s.type == "granary" and Vector2i(s.pos[0], s.pos[1]) == at:
			granary = s
	if granary == null:
		return "the granary should stand once finished (%s)" % [w.plans.size()]
	if not granary in Places.stores(w, defs, home):
		return "a granary built on the outskirts is one of home's stores"
	return _problems(w)


# --- 6. rain -------------------------------------------------------------------------------------

func _crop_field(w: World) -> Dictionary:
	var f := w.add_structure(defs, "field", Vector2i(41, 131))
	f["crop"] = {"id": "barley", "sown": w.time - 6 * Clock.DAY, "progress": 6.0, "tended": w.time - 3 * Clock.DAY, "neglect": 0, "failed": ""}
	return f


func rain_waters_the_fields() -> String:
	var w := _home(6)
	var f := _crop_field(w)
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "rain", "dry": 0}
	Farming.day(w, defs)
	if int(f.crop.get("watered", -1)) != w.time:
		return "the rain waters the field: %s" % [f.crop]
	if Farming.tending_due(w, defs, f.crop):
		return "a watered field wants no tending today"
	w.time += Clock.DAY + Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 1}
	if Farming.tending_due(w, defs, f.crop):
		return "nor tomorrow (tended four days ago, but watered yesterday)"
	var home := Places.area(w, "homestead")
	var hale = _who(w, "Hale")
	var job := Farming.next_job(w, defs, hale, home, Places.store(w, defs, hale, home))
	if String(job.get("pid", "")) == "tend_field":
		return "nobody goes out to tend a field the rain has watered"
	if ChoreList.rain_note(w, defs, home) == "":
		return "the chore board says the rain has watered the fields"
	w.time -= Clock.DAY
	if not ChoreList.rain_note(w, defs, home).contains("today"):
		return "on the day it rained, it says so: %s" % ChoreList.rain_note(w, defs, home)
	w.time += Clock.DAY
	w.time += (Farming.RAIN_DAYS) * Clock.DAY
	if not Farming.tending_due(w, defs, f.crop):
		return "three days on, it wants a hand again"
	return ""


func rain_does_not_weed() -> String:
	var w := _home(6)
	var f := _crop_field(w)
	f.crop.tended = w.time - 9 * Clock.DAY
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "rain", "dry": 0}
	Farming.day(w, defs)
	if Farming.due_at(w, defs, f.crop) != int(f.crop.tended) + int(Farming.RAIN_MOST * 5.0) * Clock.DAY:
		return "rain holds tending off no further than twice its interval from the last hand: %s" % [f.crop]
	w.time += 2 * Clock.DAY
	Farming.day(w, defs)
	if int(f.crop.neglect) != 1:
		return "eleven days untended, rain or no rain, is neglect: %s" % [f.crop]
	return ""


func snow_and_drought_do_not() -> String:
	var w := _home(6)
	var f := _crop_field(w)
	# 0.61 (Weather.sky): a wet day falls as snow only while the air is below freezing, so the
	# snow is made by a hard frost (the day's offset); above freezing the same day is rain.
	w.weather = {"day": Clock.day(w.time), "offset": -40.0, "sky": "snow", "dry": 0}
	Farming.day(w, defs)
	if f.crop.has("watered"):
		return "snow is no watering"
	# A summer drought: tended three days ago is due.
	w.time = Clock.year_seconds(defs.config.calendar) / 4 + 5 * Clock.DAY
	f.crop.tended = w.time - 2 * Clock.DAY
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": int(defs.config.climate.weather.drought_days)}
	if not Farming.tending_due(w, defs, f.crop):
		return "in a drought a field tended two days ago wants tending"
	return ""


# --- 7. the handcart -----------------------------------------------------------------------------

func a_full_pack_takes_the_handcart() -> String:
	var w := _home(10)
	var pc := w.pc_entity()
	var hut := _first_hut(w)
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	Inventory.add(hut.storage, "handcart", 1)
	w.ledger_change("handcart", 1)
	var stone_w := float(defs.get_def("items", "stone").weight)
	var room := Inventory.carry_limit(defs, pc) - Inventory.weight(defs, pc.inventory)
	var n := int(floor(room / stone_w))
	Inventory.add(pc.inventory, "stone", n)
	w.ledger_change("stone", n)
	if Inventory.weight(defs, pc.inventory) + float(defs.get_def("items", "handcart").weight) <= Inventory.carry_limit(defs, pc):
		return "the check wants a pack too full for the cart without it"
	var why := Commands.apply(w, defs, {"type": "take", "item": "handcart", "qty": 1, "at": int(hut.id)})
	if why != "" or Inventory.count(pc.inventory, "handcart") != 1:
		return "a full pack takes up the handcart (its carry counts at once): %s" % why
	# And the limit a cart brings, before it's in the pack (buying one, making one).
	Inventory.take(pc.inventory, "handcart", 1)
	w.ledger_change("handcart", -1)
	if absf(Inventory.limit_with(defs, pc, ["handcart"]) - 4.0 * Inventory.carry_limit(defs, pc)) > 0.01:
		return "a cart about to be carried counts its carry_mult: %s" % Inventory.limit_with(defs, pc, ["handcart"])
	return _problems(w)
