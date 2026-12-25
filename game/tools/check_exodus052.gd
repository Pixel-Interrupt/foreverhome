extends SceneTree
## 0.52: exodus (sim/systems/exodus.gd). A crowded village sheds a group, partners and children
## together; the group founds a village where a site is free (named, with a home, run by the tiers
## and the day step, kept through a save), settles a place standing empty, or goes to the city
## when there's nowhere and the village is past its cap or the world at its ceiling; the player's
## household never leaves; an uncrowded world is left exactly as it was (no state, no draw).
## The notices are view/main.gd's: tools/ui_exodus052_check.gd. tests/test_exodus052.py runs both.
##   godot --headless --path game --script res://tools/check_exodus052.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Codec := preload("res://sim/save/codec.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const EventText := preload("res://view/event_text.gd")
const SkipStory := preload("res://view/skip_story.gd")
const LifeStory := preload("res://view/life_story.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-22T00:00:00Z"

var defs: Defs
var cfg0 := {}


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	cfg0 = defs.config.exodus.duplicate(true)
	var failed := 0
	var names := ["an_uncrowded_world_is_left_as_it_was", "a_crowded_village_sheds_a_group", "live_play_sheds_in_the_night",
			"partners_and_children_stay_together", "a_new_village_is_founded_when_a_place_is_free", "the_new_village_lives",
			"a_place_standing_empty_is_settled", "the_city_when_nowhere_is_free", "the_city_at_the_worlds_ceiling",
			"the_struggling_stay_when_nowhere_is_free", "the_players_household_never_leaves"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		defs.config.exodus = cfg0.duplicate(true)
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	# the first morning of spring (a season for setting out)
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != "spring":
		w.time += Clock.DAY
	return w


func _place(w: World, pid: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == pid:
			return p
	return {}


## `n` grown strangers who live at `pid` (no ties: nobody there knows them yet).
func _crowd(w: World, pid: String, n: int, years := 30) -> Array:
	var out := []
	var y := Clock.year_seconds(defs.config.calendar)
	for i in n:
		out.append(Chronicle._new_adult(w, defs, "Crowd %d" % i, w.time - (years + i % 7) * y, pid))
	return out


## Food in a place's stores: `qty` dried berries in the first, after emptying every store of food.
func _food(w: World, pid: String, qty: int) -> void:
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	for s in Places.stores(w, defs, Places.area(w, pid)):
		for st in s.storage.duplicate():
			if float(nut.get(String(st.item), 0.0)) > 0.0:
				w.ledger_change(st.item, -int(Inventory.take(s.storage, st.item, 99999).qty))
	if qty > 0:
		var s = Raids.store_in(w, Places.area(w, pid))
		Inventory.add(s.storage, "dried_berries", qty)
		w.ledger_change("dried_berries", qty)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## `n` days of the day step, as a skip has them (everyone out of the bubble but the player).
func _skip_days(w: World, n: int) -> void:
	Lazy.l("res://sim/systems/tier3.gd").lift_all(w, defs)
	w.skipping = true
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.tier == 1 and id != w.pc and Places.home_id(w, e) != "":
			Tiers.demote(w, defs, e)
	for d in n:
		Chronicle.day(w, defs)
	w.skipping = false
	var pc := w.pc_entity()
	if pc.tier != 1:
		Tiers.promote(w, defs, pc)


## A pair of the crowd as partners: the leader of a group of two.
func _pair(w: World, crowd: Array):
	Social.form(w, "partner", crowd[0].id, crowd[1].id)
	return crowd[0]


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


# --- the checks -------------------------------------------------------------------------------

func an_uncrowded_world_is_left_as_it_was() -> String:
	var w := _world()
	var dice: int = w.rng.state
	for d in 30:
		w.time += Clock.DAY
		Exodus.day(w, defs)
	if w.rng.state != dice:
		return "no village is crowded: there should have been no draw"
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.ai.has(Exodus.KEY):
			return "%s has a wish to leave in an uncrowded world" % e.name
	for id in w.place_ids.values():
		if w.entities[int(id)].ai.has(Exodus.REST):
			return "no place should be marked"
	return ""


func a_crowded_village_sheds_a_group() -> String:
	var w := _world()
	_crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)   # crowded, not hungry
	var people: Array = Places.members(w, "brackenford").duplicate()
	var before := people.size()
	var p := Exodus.pressure(w, defs, _place(w, "brackenford"), people)
	if not bool(p.crowded) or String(p.why) != "crowded" or float(p.c) <= 0.0:
		return "%d at Brackenford should be crowded: %s" % [before, p]
	for name in ["homestead", "hermitage", "eastmere"]:
		var q := Exodus.pressure(w, defs, _place(w, name), Places.members(w, name))
		if float(q.c) != 0.0:
			return "%s (%d) shouldn't be pressed: %s" % [name, Places.members(w, name).size(), q]
	var ev = null
	var days := 0
	for d in 30:
		w.time += Clock.DAY
		days += 1
		Exodus.day(w, defs)
		var got := _events(w, "exodus")
		if not got.is_empty():
			ev = got[0]
			break
	if ev == null:
		return "nobody left a village of %d in thirty days of spring and summer" % before
	if String(ev.data.place) != "brackenford":
		return "the group should have come from Brackenford: %s" % [ev.data]
	var n: int = (ev.data.names as Array).size()
	var after := Places.members(w, "brackenford").size()
	if n < 1 or after != before - n:
		return "Brackenford had %d, %d left, %d remain" % [before, n, after]
	if after < int(defs.config.exodus.keep_at_least):
		return "too few were left behind"
	for id in ev.who:
		var e = w.entities[int(id)]
		if Places.home_id(w, e) == "brackenford":
			return "%s left but still lives at Brackenford" % e.name
		if e.ai.has(Exodus.KEY):
			return "%s's wish to leave should be spent" % e.name
	var stayed := Places.members(w, "brackenford").filter(func(e): return e.ai.has(Exodus.KEY))
	print("  day %d: %s  (%d still minded to go)" % [days, EventText.sentence(ev, w, defs), stayed.size()])
	# the village rests between groups
	var rest := int(defs.config.exodus.rest_days)
	var n_ev := _events(w, "exodus").size()
	for d in rest - 1:
		w.time += Clock.DAY
		Exodus.day(w, defs)
	if _events(w, "exodus").filter(func(e2): return String(e2.data.place) == "brackenford").size() != n_ev:
		return "a second group left Brackenford within %d days" % rest
	return _problems(w)


func live_play_sheds_in_the_night() -> String:
	var w := _world()
	var crowd := _crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)
	defs.config.exodus.leave_chance = 1.0
	for e in crowd:
		e.ai[Exodus.KEY] = 2000
	var at := w.time - w.time % Clock.DAY + Clock.DAY   # the coming midnight
	# 0.55: the night is spread over the small hours; a place's exodus ends its part (Night).
	Sim.run(w, defs, at - w.time - Clock.MINUTE)
	if not _events(w, "exodus").is_empty():
		return "nobody should go before the night"
	Sim.run(w, defs, 3 * Clock.HOUR + Clock.MINUTE)
	var got := _events(w, "exodus")
	if got.size() != 1:
		return "one group should have left in the small hours: %d" % got.size()
	if int(got[0].t) < at or int(got[0].t) > at + 3 * Clock.HOUR:
		return "they left in the small hours: %s" % Clock.describe(int(got[0].t), defs.config.calendar)
	print("  %s %s" % [Clock.describe(int(got[0].t), defs.config.calendar), EventText.sentence(got[0], w, defs)])
	Sim.run(w, defs, 6 * Clock.HOUR)
	for id in got[0].who:
		var e = w.entities[int(id)]
		if e.alive and (e.pos == null or not w.map.walkable(e.pos)):
			return "%s went nowhere walkable" % e.name
	return _problems(w)


func partners_and_children_stay_together() -> String:
	var w := _world()
	var crowd := _crowd(w, "brackenford", 22)
	var L = crowd[0]
	var P = crowd[1]
	var Q = crowd[2]
	var Y = crowd[3]
	var F = crowd[4]
	var y := Clock.year_seconds(defs.config.calendar)
	Social.form(w, "partner", L.id, P.id)
	var arrive: int = w.time + int(defs.config.chronicle.come_of_age_years) * y
	var kit := {"name": "Kit", "born": w.time, "parents": [L.id, P.id], "home": "brackenford", "arrive": arrive, "people": ""}
	var pip := {"name": "Pip", "born": w.time, "parents": [P.id, Q.id], "home": "brackenford", "arrive": arrive, "people": ""}
	w.pending.append(kit)
	w.pending.append(pip)
	Y.born = w.time - 20 * y
	Social.form(w, "parent", L.id, Y.id)
	Social.form(w, "friend", L.id, F.id)
	Social.shift(w, L.id, F.id, 60.0)
	Social.shift(w, F.id, L.id, 60.0)
	F.ai[Exodus.KEY] = 600
	var people: Array = Places.members(w, "brackenford").duplicate()
	var g := Exodus.form_group(w, defs, L, people)
	if g.is_empty():
		return "the group should form"
	var ids := {}
	for e in g.people:
		ids[e.id] = true
	for e in [L, P, Q, Y, F]:
		if not ids.has(e.id):
			return "%s should be in the group (partner, a child's other parent, a young son or daughter, a friend minded to go): %s" % [e.name, g.people.map(func(x): return x.name)]
	if ids.size() != 5:
		return "only those five: %s" % [g.people.map(func(x): return x.name)]
	if not g.children.has(kit) or not g.children.has(pip):
		return "both children still growing up go with their parents: %s" % [g.children]
	# a partner who can't go keeps the leader home; so does a child's other parent who can't
	P.ai["raid"] = {}
	if not Exodus.form_group(w, defs, L, people).is_empty():
		return "with their partner held, the leader's household can't go whole"
	P.ai.erase("raid")
	Q.ai["raid"] = {}
	if not Exodus.form_group(w, defs, L, people).is_empty():
		return "with Pip's other parent held, P (and so L) can't go"
	Q.ai.erase("raid")
	# a friend not minded to go stays; a young adult with a partner of their own is their own household
	F.ai[Exodus.KEY] = 100
	var Z = crowd[5]
	Social.form(w, "partner", Y.id, Z.id)
	g = Exodus.form_group(w, defs, L, people)
	var names: Array = g.people.map(func(x): return x.name)
	if names.has(F.name) or names.has(Y.name) or names.has(Z.name):
		return "the friend not minded to go and the partnered son stay: %s" % [names]
	# to the city: everyone in it goes, the children with them
	var ledger_before: int = int(w.ledger.get("dried_berries", 0))
	var data := Exodus.go(w, defs, _place(w, "brackenford"), g, {"kind": Exodus.CITY}, "crowded")
	for e in g.people:
		if e.alive or not Exodus.gone(e) or e.pos != null or not e.inventory.is_empty():
			return "%s should be gone to the city" % e.name
	if w.pending.has(kit) or w.pending.has(pip):
		return "the children went with them"
	if not w.pending.is_empty():
		return "nobody else's children went: %s" % [w.pending]
	print("  %s" % EventText.sentence(_events(w, "exodus")[-1], w, defs))
	return _problems(w)


func a_new_village_is_founded_when_a_place_is_free() -> String:
	var w := _world()
	_crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)
	var place := _place(w, "brackenford")
	var people: Array = Places.members(w, "brackenford").duplicate()
	var leader = people.filter(func(e): return e.name.begins_with("Crowd"))[0]
	var mate = people.filter(func(e): return e.name.begins_with("Crowd"))[1]
	Social.form(w, "partner", leader.id, mate.id)
	var g := Exodus.form_group(w, defs, leader, people)
	if g.is_empty():
		return "the group should form"
	var places_before := w.map.places.size()
	var dest := Exodus.destination(w, defs, place, g, Exodus.population(w), true)
	if String(dest.get("kind", "")) != "found":
		return "with every place lived in, the group should found a village: %s" % [dest]
	var stored_before := Places.food_at(w, defs, place.area)
	var data := Exodus.go(w, defs, place, g, dest, "crowded")
	var pid := String(data.to)
	var np := _place(w, pid)
	if np.is_empty() or w.map.places.size() != places_before + 1 or not bool(np.get("founded", false)):
		return "the new village should be on the map: %s" % [w.map.places.map(func(p): return p.id)]
	var pe = w.entities[int(w.place_ids[pid])]
	if String(pe.name) == "" or Places.label(w, pid) != String(pe.name) or Newcomer.name_key(String(pe.name)) == Newcomer.name_key("Brackenford"):
		return "it should have a name of its own: %s / %s" % [pe.name, Places.label(w, pid)]
	if int(pe.ai.get("head", -1)) != int(leader.id):
		return "the leader should head it"
	var area: Rect2i = np.area
	for p in w.map.places:
		if String(p.id) == pid:
			continue
		var b: Rect2i = p.area
		if area.intersects(b.grow(int(defs.config.exodus.site.gap) - 1)):
			return "%s's area %s is too near %s %s" % [pid, area, p.id, b]
	var stores: Array = Places.stores(w, defs, area)
	if stores.is_empty():
		return "it should have a home with a store"
	var food := Places.food_at(w, defs, area)
	if food <= 0.0:
		return "they should have brought their share of the food"
	var share: float = stored_before * float(g.people.size()) / float(people.size())
	if food > share * 1.05 + 20.0:
		return "they took more than their share: %.0f of %.0f (share %.0f)" % [food, stored_before, share]
	for e in g.people:
		if Places.home_id(w, e) != pid:
			return "%s should live at %s" % [e.name, pid]
		if e.bed == null or not area.grow(Places.OUTSKIRTS).has_point(e.bed):
			return "%s should have a bed there: %s" % [e.name, e.bed]
		if e.pos == null or not w.map.walkable(e.pos):
			return "%s should be set down there" % e.name
	print("  %s (%s, %d in its store)" % [EventText.sentence(_events(w, "exodus")[-1], w, defs), area, roundi(food / Raids.per_day_food(defs))])
	return _problems(w)


func the_new_village_lives() -> String:
	var w := _world()
	_crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)
	var place := _place(w, "brackenford")
	var people: Array = Places.members(w, "brackenford").duplicate()
	var crowd: Array = people.filter(func(e): return e.name.begins_with("Crowd"))
	Social.form(w, "partner", crowd[0].id, crowd[1].id)
	var g := Exodus.form_group(w, defs, crowd[0], people)
	var dest := Exodus.destination(w, defs, place, g, Exodus.population(w), true)
	if String(dest.get("kind", "")) != "found":
		return "no site found: %s" % [dest]
	var pid := String(Exodus.go(w, defs, place, g, dest, "crowded").to)
	# a few days skipped, then live hours: the day step and the tiers run it as any village
	_skip_days(w, 3)
	var why := _problems(w)
	if why != "":
		return "after the day step: " + why
	Sim.run(w, defs, 8 * Clock.HOUR)
	why = _problems(w)
	if why != "":
		return "live: " + why
	var tiers := {}
	for e in g.people:
		if e.alive:
			tiers[e.tier] = int(tiers.get(e.tier, 0)) + 1
			if Places.home_id(w, e) != pid:
				return "%s no longer lives there: %s" % [e.name, Places.home_id(w, e)]
	print("  %s, %d tiles from the player: tiers %s" % [Places.label(w, pid), roundi((Vector2(Places.area(w, pid).get_center()) - Vector2(w.pc_entity().pos)).length()), tiers])
	# far from the player it lives a day at a time (tier 3), as any far village does
	var pc := w.pc_entity()
	pc.pos = Lazy.l("res://sim/systems/villages.gd").arrival_spot(w, "eastmere")
	Sim.run(w, defs, Clock.DAY)
	why = _problems(w)
	if why != "":
		return "with the player at Eastmere: " + why
	var t3: int = g.people.filter(func(e): return e.alive and e.tier == 3).size()
	if t3 == 0:
		return "with the player at Eastmere, %s should be far (tier 3): tiers %s" % [Places.label(w, pid), g.people.map(func(e): return e.tier)]
	print("  the player at Eastmere: %d of them in tier 3 after a day" % t3)
	# kept through a save
	var d := Codec.to_dict(w, defs, "check")
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs)
	if back.world == null:
		return "reload: %s" % back.error
	var w2: World = back.world
	w2.checks = true
	var np := _place(w2, pid)
	if np.is_empty() or np.area != Places.area(w, pid) or Places.label(w2, pid) != Places.label(w, pid):
		return "the village should be on the reloaded map as it was: %s" % [np]
	if w2.map.places.size() != w.map.places.size() or w2.map.places_sig != w.map.places_sig:
		return "the reloaded map should have the same places"
	for e in g.people:
		var e2 = w2.entities[e.id]
		if e2.alive and Places.home_id(w2, e2) != pid:
			return "%s should still live there after a reload" % e2.name
	Sim.run(w2, defs, 2 * Clock.HOUR)
	why = _problems(w2)
	if why != "":
		return "after a reload: " + why
	# and the next group may go there no more: it's a place like any other (too near to found beside)
	if not Exodus._too_near(w2, Places.area(w2, pid).grow(5), int(defs.config.exodus.site.gap)):
		return "a site beside it should count as too near"
	return ""


func a_place_standing_empty_is_settled() -> String:
	var w := _world()
	_crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)
	var maud = _who(w, "Maud")
	if maud == null:
		return "no Maud"
	Moving.move(w, defs, maud, "eastmere", "people")
	if not Newcomer.stands_empty(w, defs, "hermitage"):
		return "the hermitage should stand empty"
	var place := _place(w, "brackenford")
	var people: Array = Places.members(w, "brackenford").duplicate()
	var g := Exodus.form_group(w, defs, people.filter(func(e): return e.name.begins_with("Crowd"))[0], people)
	var dest := Exodus.destination(w, defs, place, g, Exodus.population(w), true)
	if String(dest.get("kind", "")) != "empty" or String(dest.get("place", "")) != "hermitage":
		return "the empty hermitage comes before founding anew: %s" % [dest]
	var data := Exodus.go(w, defs, place, g, dest, "crowded")
	for e in g.people:
		if Places.home_id(w, e) != "hermitage":
			return "%s should live at the hermitage" % e.name
	if Newcomer.lives_there(w, "hermitage") == false:
		return "someone lives there now"
	print("  %s" % EventText.sentence(_events(w, "exodus")[-1], w, defs))
	return _problems(w)


func the_city_when_nowhere_is_free() -> String:
	var w := _world()
	_crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)
	defs.config.exodus.max_villages = w.map.places.size()   # no room on the map for another
	var place := _place(w, "brackenford")
	var people: Array = Places.members(w, "brackenford").duplicate()
	var crowd: Array = people.filter(func(e): return e.name.begins_with("Crowd"))
	Social.form(w, "partner", crowd[0].id, crowd[1].id)
	var g := Exodus.form_group(w, defs, crowd[0], people)
	var dest := Exodus.destination(w, defs, place, g, Exodus.population(w), true)
	if String(dest.get("kind", "")) != Exodus.CITY:
		return "with no place free and no room for another, a crowded village sends them to the city: %s" % [dest]
	Sim.run(w, defs, Clock.HOUR)   # (the far places founded)
	var far_before := 0
	for fp in w.far.get("places", []):
		far_before += int(fp.people)
	for e in g.people:
		Inventory.add(e.inventory, "dried_berries", 5)
		w.ledger_change("dried_berries", 5)
	var before := Places.members(w, "brackenford").size()
	var data := Exodus.go(w, defs, place, g, dest, "crowded")
	var far_after := 0
	for fp in w.far.get("places", []):
		far_after += int(fp.people)
	if String(data.city) == "" or far_after != far_before + g.people.size():
		return "the city beyond the map should take them in: %s, %d -> %d" % [data.city, far_before, far_after]
	if Places.members(w, "brackenford").size() != before - g.people.size():
		return "Brackenford should be the fewer"
	var why := _problems(w)
	if why != "":
		return why
	print("  %s" % EventText.sentence(_events(w, "exodus")[-1], w, defs))
	var story: PackedStringArray = LifeStory.story(w, defs, crowd[0].id)
	if story.is_empty() or not "for the city" in story[-1]:
		return "their story should end with the city: %s" % [story]
	print("  %s" % story[-1])
	# nobody buries them, or counts them living, and a reload keeps them gone
	_skip_days(w, 3)
	for e in g.people:
		if e.pos != null or e.alive or Places.home_id(w, e) != "":
			return "%s should stay gone: %s %s" % [e.name, e.pos, e.alive]
	for s in w.structures:
		if s.has("of") and g.people.any(func(e): return int(s.of) == e.id):
			return "someone gone to the city was given a grave"
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	if back.world == null:
		return "reload: %s" % back.error
	for e in g.people:
		var e2 = back.world.entities[e.id]
		if e2.alive or e2.pos != null:
			return "%s came back on reload (%s)" % [e2.name, e2.pos]
	return _problems(w)


func the_city_at_the_worlds_ceiling() -> String:
	var w := _world()
	_crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)
	var place := _place(w, "brackenford")
	var people: Array = Places.members(w, "brackenford").duplicate()
	var g := Exodus.form_group(w, defs, _pair(w, people.filter(func(e): return e.name.begins_with("Crowd"))), people)
	var total := Exodus.population(w)
	if String(Exodus.destination(w, defs, place, g, total, true).get("kind", "")) != "found":
		return "under the ceiling a site should be found"
	defs.config.exodus.world_ceiling = total
	if String(Exodus.destination(w, defs, place, g, total, true).get("kind", "")) != Exodus.CITY:
		return "at the ceiling, the city"
	if String(Exodus.destination(w, defs, place, g, total, false).get("kind", "")) != Exodus.CITY:
		return "at the ceiling, the city even for a village under its cap"
	# past it, a village under its cap, fed and housed, is pressed by the world's numbers alone
	var w2 := _world()
	_crowd(w2, "brackenford", 8)
	_food(w2, "brackenford", 3000)
	var people2: Array = Places.members(w2, "brackenford").duplicate()
	var living := Exodus.population(w2)
	defs.config.exodus.world_ceiling = living
	var p0 := Exodus.pressure(w2, defs, _place(w2, "brackenford"), people2, living)
	defs.config.exodus.world_ceiling = living - 8
	var p1 := Exodus.pressure(w2, defs, _place(w2, "brackenford"), people2, living)
	if float(p0.c) != 0.0 or float(p1.c) <= 0.0 or String(p1.why) != "world":
		return "%d villagers, at the ceiling: no pressure (%s); past it: the world's (%s)" % [people2.size(), p0, p1]
	return ""


func the_struggling_stay_when_nowhere_is_free() -> String:
	var w := _world()
	_crowd(w, "brackenford", 10)   # 12: under the soft cap
	_food(w, "brackenford", 0)     # and nothing to eat
	defs.config.exodus.max_villages = w.map.places.size()
	var place := _place(w, "brackenford")
	var people: Array = Places.members(w, "brackenford").duplicate()
	var p := Exodus.pressure(w, defs, place, people)
	if bool(p.crowded) or String(p.why) != "food" or float(p.c) <= 0.0:
		return "a hungry village under its cap is pressed by food: %s" % [p]
	var g := Exodus.form_group(w, defs, _pair(w, people.filter(func(e): return e.name.begins_with("Crowd"))), people)
	var dest := Exodus.destination(w, defs, place, g, Exodus.population(w), false)
	if not dest.is_empty():
		return "with nowhere free on the map, a village under its cap sends nobody to the city: %s" % [dest]
	defs.config.exodus.max_villages = cfg0.max_villages
	dest = Exodus.destination(w, defs, place, g, Exodus.population(w), false)
	if String(dest.get("kind", "")) != "found":
		return "but with a site free they may found anew: %s" % [dest]
	return ""


func the_players_household_never_leaves() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	if hale == null or tamsin == null:
		return "no Hale or Tamsin"
	pc.bed = Places.free_bed(w, defs, Places.home_area(w, pc))   # (as the day's turn gives the player a bed: settle_beds)
	var crowd := _crowd(w, "homestead", 22)
	_food(w, "homestead", 3000)
	Social.form(w, "partner", pc.id, hale.id)
	tamsin.ai[Exodus.KEY] = Exodus.KEY_MOST
	hale.ai[Exodus.KEY] = Exodus.KEY_MOST
	if Exodus.stays(w, hale) != "household" or Exodus.stays(w, tamsin) != "household":
		return "Hale (partner) and Tamsin (under the player's roof) are the player's household: %s, %s (beds %s %s %s)" % [Exodus.stays(w, hale), Exodus.stays(w, tamsin), pc.bed, hale.bed, tamsin.bed]
	# someone partnered to one of the household can't lead their own unit out either
	var x = crowd[0]
	Social.form(w, "partner", x.id, tamsin.id)
	if not Exodus.form_group(w, defs, x, Places.members(w, "homestead").duplicate()).is_empty():
		return "a unit with Tamsin in it can't go"
	defs.config.exodus.leave_chance = 1.0
	defs.config.exodus.rest_days = 0
	for e in crowd:
		e.ai[Exodus.KEY] = Exodus.KEY_MOST
	for d in 30:
		w.time += Clock.DAY
		Exodus.day(w, defs)
	var left := _events(w, "exodus").filter(func(ev): return String(ev.data.place) == "homestead")
	if left.is_empty():
		return "the crowd should have left the homestead"
	for e in [pc, hale, tamsin]:
		if not e.alive or Places.home_id(w, e) != "homestead":
			return "%s left the homestead" % e.name
		for ev in left:
			if ev.who.has(e.id):
				return "%s was in a group" % e.name
	if Places.home_id(w, x) != "homestead":
		return "Tamsin's partner stays with her"
	var n := 0
	for ev in left:
		n += (ev.data.names as Array).size()
	print("  %d groups, %d people left the homestead; %d live there now, the player's household all among them" % [left.size(), n, Places.members(w, "homestead").size()])
	return _problems(w)
