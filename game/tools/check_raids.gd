extends SceneTree
## Raids and rumour (Slice 4, piece R): word of an empty store reaches the player; a
## starving village raids a stocked homestead at night, in the bubble and away from it,
## and in the day step; the robbed resent it; a fed village never raids; a raid replays
## the same from a save. tests/test_raids.py runs it.
##   godot --headless --path game --script res://tools/check_raids.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Raids := preload("res://sim/systems/raids.gd")
const News := preload("res://sim/systems/news.gd")
const Social := preload("res://sim/systems/social.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const AI := preload("res://sim/systems/ai.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Raids.always_dare = true   # (0.84 folk: these are the raid's mechanics; how often the desperate dare is check_folk084's)
	var failed := 0
	for name in ["word_of_an_empty_store", "a_fed_village_never_raids", "a_starving_village_raids_the_homestead",
			"a_watched_store_is_safe", "a_raid_while_the_player_is_away", "the_day_step_raids", "a_raid_is_the_same_after_a_reload"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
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
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _empty_food(w: World, stacks: Array) -> void:
	for s in stacks.duplicate():
		if float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(s.item, -int(s.qty))
			stacks.erase(s)


func _stock(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


## Night falls on Brackenford with nothing to eat; the homestead's store is full.
func _hungry_village(w: World) -> Dictionary:
	var village = Raids.store_in(w, Places.area(w, "brackenford"))
	var home = Raids.store_in(w, Places.area(w, "homestead"))
	_empty_food(w, village.storage)
	_empty_food(w, home.storage)
	_stock(w, home.storage, "dried_berries", 120)
	for name in ["Orrin", "Bree"]:
		var e = _who(w, name)
		_empty_food(w, e.inventory)
		e.needs["food"] = 20.0
	w.time = (w.time / Clock.DAY) * Clock.DAY + 22 * Clock.HOUR  # 22:00, spring: dark
	for name in ["Hale", "Tamsin"]:
		_who(w, name).needs["rest"] = 40.0  # tired: they go to bed, and a sleeper doesn't watch the store
	return {"village": village, "home": home}


## A walkable tile at home about `d` tiles from the store (a sleeper by the store is one
## thing; someone standing over it is another).
func _away_from(w: World, store: Dictionary, d: int, at_home := true) -> Vector2i:
	var at := Vector2i(store.pos[0], store.pos[1])
	var home := Places.area(w, "homestead")
	for r in range(d, d + 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := at + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and (home.has_point(p) or not at_home) and w.map.walkable(p) and Raids.store_in(w, Rect2i(p, Vector2i.ONE)) == null:
					return p
	return at


## Runs time an hour at a time with the player's needs kept met; invariant problems.
func _run(w: World, hours: int) -> PackedStringArray:
	var pc := w.pc_entity()
	var out := PackedStringArray()
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		out.append_array(Invariants.check(w, defs))
	return out


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


# --- scenarios ------------------------------------------------------------------------

func word_of_an_empty_store() -> String:
	# 0.38 (systems/news.gd): an empty store is news its own people carry; the player hears
	# it from them (here: by asking), and it goes in the history.
	var w := _world()
	w._defs = defs
	for village in Places.stores(w, defs, Places.area(w, "brackenford")):   # 0.38: every store counts
		_empty_food(w, village.storage)
	var p := _run(w, 2)
	if not p.is_empty():
		return "%s" % p
	if not _events(w, "heard").is_empty():
		return "no word should reach the player with nobody from Brackenford about"
	News.day(w, defs)
	var orrin = null
	for id in w.entity_ids():
		if w.entities[id].name == "Orrin":
			orrin = w.entities[id]
	if orrin == null or not orrin.ai.get("news", []).any(func(it): return it.k == "store_empty"):
		return "Brackenford's people know their store is empty"
	# 1.3 (social_information): a stranger tells a player of Social 0 only one thing, so Orrin is
	# one who thinks well of them and tells all of it: this is about the word reaching them
	w.opinions[Vector2i(orrin.id, w.pc)] = News.TELL_ALL_AT
	News.ask(w, defs, w.pc_entity(), orrin)
	var r := _events(w, "heard").filter(func(e): return e.data.k == "store_empty")
	if r.is_empty() or r[0].data.p != "brackenford":
		return "asking Orrin, the word should come: %s" % [r]
	return "" if w.events.any(func(e): return e.kind == "heard" and e.data.k == "store_empty") else "hard times go in the history"


func a_fed_village_never_raids() -> String:
	var w := _world()
	w.time = (w.time / Clock.DAY) * Clock.DAY + 22 * Clock.HOUR
	var p := _run(w, 10)
	if not p.is_empty():
		return "%s" % p
	return "" if _events(w, "raid_set_out").is_empty() and _events(w, "raided").is_empty() else "a fed village raided"


func a_starving_village_raids_the_homestead() -> String:
	var w := _world()
	var s := _hungry_village(w)
	# In the bubble, but out of sight of the store: 0.62, a player who sees a raider at home shouts
	# the house awake (Rouse.on_sight), and a housemate awake by the store turns a thief back.
	w.pc_entity().pos = _away_from(w, s.home, Combat.NEAR + 8, false)
	var hale = _who(w, "Hale")
	var t0 := Time.get_ticks_msec()
	var p := _run(w, 10)
	if not p.is_empty():
		return "%s" % p
	var out := _events(w, "raid_set_out")
	if out.is_empty():
		return "someone starving in Brackenford should set out in the night"
	var raider = w.entities[out[0].who[0]]
	var raided := _events(w, "raided")
	if raided.is_empty():
		var trail := w.events.filter(func(e): return e.kind.begins_with("raid") or e.kind in ["fled", "attacked", "engaged", "fight_over"]).map(func(e):
			return "%s@%d %s" % [e.kind, (e.t % Clock.DAY) / Clock.HOUR, e.who.map(func(i): return "%s %s %s" % [w.entities[i].name, w.entities[i].pos, w.entities[i].action.type if w.entities[i].action != null else "-"] if w.entities.has(i) else i)])
		return "%s should have reached the homestead's store within ten hours (now %s, tier %d, raid %s; store %s, pc %s; %s)" % [raider.name, raider.pos, raider.tier, raider.ai.get("raid", {}), s.home.pos, w.pc_entity().pos, trail]
	if raided[0].data["from"] != "homestead" or raided[0].data.taken.is_empty():
		return "the raid should take from the homestead's store: %s" % [raided[0].data]
	if AI.food_in(defs, s.home.storage) >= 120 * 1.5:
		return "the homestead store should be lighter"
	if Social.opinion(w, hale.id, raider.id) > -Raids.RESENTMENT + 1.0:
		return "Hale should resent %s: opinion %.0f" % [raider.name, Social.opinion(w, hale.id, raider.id)]
	if not w.events.any(func(e): return e.kind == "raided"):
		return "the raid should be in the homestead's history"
	p = _run(w, 8)
	if not p.is_empty():
		return "%s" % p
	print("  %s raided in the bubble (%d ms for 18 hours); now tier %d at %s, hostile %s" % [raider.name, Time.get_ticks_msec() - t0, raider.tier, raider.pos, raider.hostile])
	return "" if not raider.ai.has("raid") and not raider.hostile else "the raider should have gone home and stood down: %s" % [raider.ai.get("raid", {})]


## Standing by the store at night: the raider sees you and turns back empty-handed.
func a_watched_store_is_safe() -> String:
	var w := _world()
	var s := _hungry_village(w)
	w.pc_entity().pos = Places.beside(w, defs, s.home, w.pc_entity().pos)
	var p := _run(w, 10)
	if not p.is_empty():
		return "%s" % p
	if not _events(w, "raided").is_empty():
		return "a store with someone standing over it shouldn't be robbed"
	if _events(w, "raid_foiled").is_empty():
		return "the raider should have come and turned back (set out: %d)" % _events(w, "raid_set_out").size()
	var raider = w.entities[_events(w, "raid_foiled")[0].who[0]]
	p = _run(w, 8)
	# (0.91.1: four ways, the household may meet it in a fight before it turns: seen off dead is seen off)
	return "" if p.is_empty() and (not raider.alive or not raider.ai.has("raid") and not raider.hostile) else "the foiled raider should go home: %s %s (at %s, action %s, combat %s, hp %d/%d, goal %s)" % [p, raider.ai.get("raid", {}), raider.pos, raider.action, raider.combat, raider.hp, raider.hp_max, raider.ai.get("goal", "")]


## The player is away in Brackenford: the raider leaves the bubble and the journey and
## the theft happen an hour at a time in the settlement tier.
func a_raid_while_the_player_is_away() -> String:
	var w := _world()
	var s := _hungry_village(w)
	w.pc_entity().pos = Places.area(w, "brackenford").get_center()
	Sim.run(w, defs, Clock.MINUTE)
	var p := _run(w, 10)
	if not p.is_empty():
		return "%s" % p
	var raided := _events(w, "raided")
	if raided.is_empty():
		var out := _events(w, "raid_set_out")
		return "the raid should happen while the player is away (set out: %d)" % out.size()
	var raider = w.entities[raided[0].who[0]]
	if AI.food_in(defs, s.home.storage) >= 120 * 1.5 or raided[0].data.taken.is_empty():
		return "the store should be lighter"
	p = _run(w, 8)
	if not p.is_empty():
		return "%s" % p
	return "" if not raider.ai.has("raid") and not raider.hostile else "the raider should be home: %s" % [raider.ai.get("raid", {})]


func the_day_step_raids() -> String:
	var w := _world()
	var s := _hungry_village(w)
	Skip.begin(w, defs)  # demotion resets t2, so the hungry days go on after it
	for name in ["Orrin", "Bree"]:
		_who(w, name).t2["hungry_days"] = int(defs.config.raids.after_hungry_days)
	Chronicle.day(w, defs)
	var raided := _events(w, "raided")
	if raided.is_empty():
		return "the day step should raid for a village hungry %d days" % int(defs.config.raids.after_hungry_days)
	# (what they took, not what the store is down to: the household's own day puts food by as well)
	var taken: Dictionary = raided[0].data.taken
	if taken.is_empty() or not taken.keys().all(func(k): return int(taken[k]) > 0 and AI.food_in(defs, [{"item": k, "qty": 1}]) > 0.0):
		return "the raid should have taken food: %s" % [taken]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func a_raid_is_the_same_after_a_reload() -> String:
	var dir := ProjectSettings.globalize_path("user://check_raids_tmp")
	var st := Store.new(dir)
	st.wipe()
	var w := _world(5)
	_hungry_village(w)
	Sim.run(w, defs, 2 * Clock.HOUR)
	if _events(w, "raid_set_out").is_empty():
		return "the raid should be under way at the save"
	st.save(w, defs, "t")
	var w2: World = st.load_world(defs).world
	w2.checks = true
	st.wipe()
	for x in [w, w2]:
		_run(x, 8)
	var a := Codec.to_dict(w, defs, "t")
	var b := Codec.to_dict(w2, defs, "t")
	a.erase("saved_at_utc")
	b.erase("saved_at_utc")
	return "" if Codec.to_json(a) == Codec.to_json(b) else "a raid should replay the same from a save"
