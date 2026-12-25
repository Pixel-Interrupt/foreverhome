extends SceneTree
## 0.45, people (the player's notes from 0.43): a caller flickering at the bubble's edge, two
## villagers with one look, a friend walking across the map to say a trader was on the road.
## tests/test_people045.py runs it:
##   godot --headless --path game --script res://tools/check_people045.gd [-- --exports /abs/dir]
## With --exports (a folder holding the player's foreverhome-2026-11-18-day120.json and day130.json),
## each item is also played out from their world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Store := preload("res://sim/save/store.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const News := preload("res://sim/systems/news.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const TileArt := preload("res://view/tile_art.gd")
const Pictures := preload("res://view/pictures.gd")
const MapView := preload("res://view/map_view.gd")
const Args := preload("res://tools/args.gd")

const DAY120 := "foreverhome-2026-11-18-day120.json"
const DAY130 := "foreverhome-2026-11-18-day130.json"

var defs: Defs
var exports := ""
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	exports = String(Args.parse().get("exports", ""))
	for name in [
			# 1. the bubble's edge
			"a_caller_promoted_near_the_player_is_not_sent_home", "a_walk_ending_back_in_the_bubble_stops_where_they_are",
			"a_caller_comes_in_without_flickering", "sleepers_still_come_back_in_bed", "away_people_are_not_drawn",
			# 2. looks
			"looks_come_from_the_id_and_vary", "the_cast_all_look_different", "the_same_person_is_drawn_the_same_way",
			"the_players_look_is_their_own", "the_old_go_grey_and_peoples_keep_their_looks",
			# 3. calls and word of a trader
			"a_friend_does_not_chase_the_player_into_the_wilds", "a_friend_too_far_away_does_not_call",
			"a_friend_still_calls_at_home", "a_far_trader_is_quiet_news", "calls_survive_a_save"]:
		_report(name, call(name))
	if exports != "":
		for name in ["export_corwen_comes_in_once", "export_orrin_and_perrin_differ", "export_aldiths_call"]:
			_report(name, call(name))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _report(name: String, msg: String) -> void:
	print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _who(w, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.name == name:
			return e
	return null


func _feed(w, list: Array) -> void:
	for e in list:
		for n in defs.ids("needs"):
			e.needs[n] = 100.0


func _befriend(w, a, b) -> void:
	if Social.bonds_between(w, a.id, b.id, "friend").is_empty():
		Social.form(w, "friend", a.id, b.id)
	w.opinions[Vector2i(a.id, b.id)] = 60.0
	w.opinions[Vector2i(b.id, a.id)] = 60.0


func _events(w, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind and int(ev.t) >= since)


func _d(a: Vector2i, b: Vector2i) -> float:
	return (Vector2(a) - Vector2(b)).length()


func _r() -> float:
	return float(defs.config.tiers.bubble_radius)


func _problems(w) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## Runs `minutes` a minute at a time, watching `e`'s tier: [flips, the furthest from the
## player anyone was put on a promotion, positions seen while tier 1 far from the player].
func _watch(w, e, minutes: int, until := Callable()) -> Dictionary:
	var pc = w.pc_entity()
	var flips := 0
	var worst := 0.0
	var was: int = e.tier
	for m in minutes:
		Sim.run(w, defs, 60)
		_feed(w, [pc])
		if e.tier != was:
			flips += 1
			if e.tier == 1:
				worst = maxf(worst, _d(e.pos, pc.pos))
			was = e.tier
		if until.is_valid() and until.call():
			break
	return {"flips": flips, "worst": worst}


## The player's world from an export, ready to run.
func _export(file: String):
	var r := Store.read_world_file(exports.path_join(file), defs)
	if r.world == null:
		return null
	r.world._defs = defs
	return r.world


# --- 1. the bubble's edge ------------------------------------------------------------------

## The player's day 120 (winter 15, 13:30): Corwen, calling, had been demoted beside Wren with
## t2.activity "calling"; promotion placed him by that activity's anchor, his bed in
## Brackenford, 150 tiles off: demoted again the next minute, set down at his walk's end
## beside her, promoted, and round again.
func a_caller_promoted_near_the_player_is_not_sent_home() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	_befriend(w, pc, orrin)
	_feed(w, [pc, orrin])
	orrin.ai["calling"] = {"from": w.time, "until": w.time + 9 * Clock.HOUR, "met": false, "packed": true}
	Tiers.demote(w, defs, orrin)
	orrin.t2 = {"activity": "calling"}
	orrin.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	Tiers.promote(w, defs, orrin)
	if _d(orrin.pos, pc.pos) > _r():
		return "promoted %.0f tiles from Wren (at %s): straight out of the bubble again" % [_d(orrin.pos, pc.pos), orrin.pos]
	return _problems(w)


func a_walk_ending_back_in_the_bubble_stops_where_they_are() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	var from: Vector2i = orrin.pos
	var to := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	orrin.action = {"type": "walk", "path": [[from.x - 1, from.y], [to.x, to.y]], "progress": 0}
	orrin.tier = 1
	Tiers.update(w, defs)
	if orrin.tier != 2:
		return "Orrin, %.0f tiles off, should be away" % _d(orrin.pos, pc.pos)
	if orrin.pos != from:
		return "set down at %s (%.0f tiles from Wren), not where he was (%s)" % [orrin.pos, _d(orrin.pos, pc.pos), from]
	# a walk that ends away from the player still ends at its end (M5)
	var hale = _who(w, "Hale")
	pc.pos = Vector2i(300, 300) if w.map.walkable(Vector2i(300, 300)) else pc.pos + Vector2i(0, 120)
	var dest: Vector2i = hale.pos + Vector2i(1, 0)
	hale.action = {"type": "walk", "path": [[dest.x, dest.y]], "progress": 0}
	Tiers.update(w, defs)
	if hale.tier != 2 or hale.pos != dest:
		return "a walk ending away from the player should end at its end (%s, tier %d)" % [hale.pos, hale.tier]
	return ""


func a_caller_comes_in_without_flickering() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	_befriend(w, pc, orrin)
	_feed(w, [pc, orrin])
	w.time = (w.time / Clock.DAY + 1) * Clock.DAY + 10 * Clock.HOUR
	orrin.ai["calling"] = {"from": w.time, "until": w.time + 9 * Clock.HOUR, "met": false}
	# the export's state: tier 1 in his bed, 150 tiles off, on a walk to Wren's side
	orrin.tier = 1
	orrin.pos = orrin.bed
	orrin.t2 = {"activity": "calling"}
	var r := _watch(w, orrin, 8 * 60, func(): return not _events(w, "visit").is_empty())
	if _events(w, "visit").is_empty():
		return "Orrin should have arrived and called (at %s, tier %d)" % [orrin.pos, orrin.tier]
	if int(r.flips) > 2:
		return "%d tier changes on the way: flickering" % r.flips
	if float(r.worst) > _r():
		return "promoted %.0f tiles from the player" % r.worst
	return _problems(w)


func sleepers_still_come_back_in_bed() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	Tiers.demote(w, defs, hale)
	hale.action = {"type": "sleep", "since": w.time, "forced": false}
	hale.pos = Vector2i(100, 100)
	Tiers.promote(w, defs, hale)
	return "" if hale.pos == hale.bed and hale.action != null else "a sleeper should come back in bed, asleep"


func away_people_are_not_drawn() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	if not MapView.shown_on_map(orrin):
		return "someone in the bubble should be drawn"
	Tiers.demote(w, defs, orrin)
	return "" if not MapView.shown_on_map(orrin) else "someone away in the settlement tier has no place to be drawn"


# --- 2. looks ------------------------------------------------------------------------------

func _img(tex: Texture2D) -> PackedByteArray:
	return tex.get_image().get_data()


func looks_come_from_the_id_and_vary() -> String:
	var seen := {}
	var tunics := {}
	var hats := 0
	for id in range(1, 401):
		var f := TileArt.folk_look(id)
		seen[var_to_str(f)] = true
		tunics[f.tunic] = int(tunics.get(f.tunic, 0)) + 1
		if not (f.hat as Dictionary).is_empty():
			hats += 1
	if seen.size() < 395:
		return "400 ids give only %d looks" % seen.size()
	if tunics.size() != TileArt.FOLK_TUNICS.size():
		return "only %d of the %d shirt colours used" % [tunics.size(), TileArt.FOLK_TUNICS.size()]
	for t in tunics:
		if int(tunics[t]) > 400 / TileArt.FOLK_TUNICS.size() * 2:
			return "%s is worn by %d of 400" % [t, tunics[t]]
	if hats < 60 or hats > 140:
		return "%d of 400 in hats (about a quarter wanted)" % hats
	# neighbouring ids (a household's children, a migrant party) don't come out alike
	var alike := 0
	for id in range(1, 400):
		var a := TileArt.folk_look(id)
		var b := TileArt.folk_look(id + 1)
		if a.hair == b.hair and a.hair_block == b.hair_block and a.tunic == b.tunic:
			alike += 1
	return "" if alike <= 4 else "%d neighbouring ids share hair and shirt" % alike


func the_cast_all_look_different() -> String:
	var w := _world()
	var seen := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or id == w.pc:
			continue
		var k := _img(Pictures.figure(w, defs, e))
		if seen.has(k):
			return "%s looks just like %s" % [e.name, seen[k]]
		seen[k] = e.name
	# newcomers share one colour in the data: their shirts are dyed by id instead
	var colours := {}
	for id in range(500, 520):
		colours[TileArt.folk_look(id).tunic] = true
	return "" if colours.size() >= 8 else "twenty newcomers in %d colours" % colours.size()


func the_same_person_is_drawn_the_same_way() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var a := _img(Pictures.figure(w, defs, orrin))
	var state = w.rng.state
	TileArt._cache.clear()
	var b := _img(Pictures.figure(w, defs, orrin))
	if a != b:
		return "drawn two ways"
	if w.rng.state != state:
		return "a look drew on world.rng"
	var tunic := Color(String(orrin.colour))
	var img: Image = Pictures.figure(w, defs, orrin).get_image()
	for y in 16:
		for x in 16:
			if img.get_pixel(x, y).is_equal_approx(tunic):
				return ""
	return "the map's own cast keep their colour (Orrin's %s isn't in his sprite)" % orrin.colour


func the_players_look_is_their_own() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var mine := _img(Pictures.figure(w, defs, pc))
	if mine != _img(TileArt.player({})):
		return "the player should keep the player's figure"
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and id != w.pc and _img(Pictures.figure(w, defs, e)) == mine:
			return "%s looks like the player" % e.name
	return ""


func the_old_go_grey_and_peoples_keep_their_looks() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var born: int = orrin.born
	orrin.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	var young := _img(Pictures.figure(w, defs, orrin))
	orrin.born = w.time - 70 * Clock.year_seconds(defs.config.calendar)
	var old := _img(Pictures.figure(w, defs, orrin))
	orrin.born = born
	if young == old:
		return "seventy should look older than thirty"
	for p in defs.ids("peoples"):
		var look: Dictionary = defs.get_def("peoples", p)
		if TileArt.villager(77, look).get_image().is_invisible():
			return "a %s isn't drawn" % p
		if look.has("skin") and _img(TileArt.villager(77, look)) == _img(TileArt.villager(77, {})):
			return "a %s looks like anyone else" % p
	return ""


# --- 3. calls and word of a trader ---------------------------------------------------------

func _call_from(w, e, hours_from := 1) -> void:
	w.time = (w.time / Clock.DAY + 1) * Clock.DAY + 8 * Clock.HOUR
	e.ai["calling"] = {"from": w.time + hours_from * Clock.HOUR, "until": w.time + 10 * Clock.HOUR, "met": false}


func a_friend_does_not_chase_the_player_into_the_wilds() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	_befriend(w, pc, orrin)
	_feed(w, [pc, orrin])
	var wild := Vector2i(170, 229)   # where Wren was searching a ruin when Aldith came
	if not w.map.walkable(wild):
		wild = Places.free_beside(w, Rect2i(wild, Vector2i.ONE), wild)
	pc.pos = wild
	_call_from(w, orrin)
	var t0: int = w.time
	var start: Vector2i = orrin.pos
	for m in 10 * 60:
		Sim.run(w, defs, 60)
		_feed(w, [pc, orrin])
	if not _events(w, "visit", t0).is_empty():
		return "Orrin walked out to the wilds to call"
	if _events(w, "call_given_up", t0).is_empty() or orrin.ai.has("calling"):
		return "the call should have been given up"
	if _d(orrin.pos, start) > 30:
		return "Orrin set off anyway (%.0f tiles from home)" % _d(orrin.pos, start)
	# the player heading off after the caller set out: given up on the road
	var w2 := _world()
	var pc2 = w2.pc_entity()
	var orrin2 = _who(w2, "Orrin")
	_befriend(w2, pc2, orrin2)
	_feed(w2, [pc2, orrin2])
	_call_from(w2, orrin2)
	var t2: int = w2.time
	for m in 100:   # an hour and forty minutes: he set out at nine
		Sim.run(w2, defs, 60)
		_feed(w2, [pc2, orrin2])
	if not orrin2.ai.has("calling") or _d(orrin2.pos, orrin2.bed) < 20:
		return "Orrin should be on the road by now (at %s)" % orrin2.pos
	pc2.pos = wild
	for m in 8 * 60:
		Sim.run(w2, defs, 60)
		_feed(w2, [pc2, orrin2])
	if not _events(w2, "visit", t2).is_empty():
		return "Orrin followed Wren into the wilds (%s)" % Clock.describe(int(_events(w2, "visit", t2)[0].t), defs.config.calendar)
	return "" if not _events(w2, "call_given_up", t2).is_empty() else "the call on the road should have been given up"


func a_friend_too_far_away_does_not_call() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var far = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and Places.home_id(w, e) == "eastmere":
			far = e
			break
	if far == null:
		return "no one of Eastmere in this world"
	_befriend(w, pc, far)
	for i in 120:
		w.time += Clock.DAY
		far.ai.erase("called_at")
		Kindness.day(w, defs)
		if far.ai.has("calling"):
			return "%s, ~%.0f tiles off, set out to call" % [far.name, _d(Kindness._home_middle(w, far), Kindness._home_middle(w, pc))]
	return ""


func a_friend_still_calls_at_home() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	_befriend(w, pc, orrin)
	_feed(w, [pc, orrin])
	pc.pos = w.map.spawn
	_call_from(w, orrin)
	var t0: int = w.time
	for m in 9 * 60:
		Sim.run(w, defs, 60)
		_feed(w, [pc, orrin])
		if not _events(w, "visit", t0).is_empty():
			break
	if _events(w, "visit", t0).is_empty():
		return "Orrin should have called at the homestead (at %s, tier %d)" % [orrin.pos, orrin.tier]
	var chosen := false
	var o2 = _who(w, "Bree")
	_befriend(w, pc, o2)
	for i in 120:
		w.time += Clock.DAY
		o2.ai.erase("called_at")
		orrin.ai.erase("calling")
		Kindness.day(w, defs)
		if o2.ai.has("calling"):
			chosen = true
			break
	return "" if chosen else "a friend from Brackenford should still decide to call"


func a_far_trader_is_quiet_news() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var gate: Vector2i = Vector2i(383, 123)
	var far_it := {"k": "trader", "p": "far:4", "t": w.time, "a": -1, "nm": "Naeris", "s": "Harrowgate", "x": gate.x, "y": gate.y}
	if News.matters(w, defs, pc, far_it):
		return "a trader at the far gate shouldn't be said aloud"
	var home: Rect2i = Places.home_area(w, pc)
	var near_it := far_it.duplicate()
	near_it.x = home.position.x + 20
	near_it.y = home.position.y
	if not News.matters(w, defs, pc, near_it):
		return "a trader near home is worth saying"
	# it is still heard, quietly: in the News sheet
	var hale = _who(w, "Hale")
	hale.ai["news"] = [far_it.duplicate()]
	News.tell(w, defs, hale, pc, 3)
	var heard := _events(w, "heard")
	if heard.is_empty():
		return "the trader should still be heard"
	return "" if not bool(heard[-1].data.get("loud", true)) else "heard aloud"


func calls_survive_a_save() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	_befriend(w, pc, orrin)
	pc.pos = Vector2i(170, 229) if w.map.walkable(Vector2i(170, 229)) else pc.pos
	_call_from(w, orrin)
	var Codec = load("res://sim/save/codec.gd")
	for m in 120:
		Sim.run(w, defs, 60)
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	var w2 = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs).world
	for m in 120:
		Sim.run(w, defs, 60)
		Sim.run(w2, defs, 60)
	var a: Dictionary = Codec.to_dict(w, defs, "t")
	var b: Dictionary = Codec.to_dict(w2, defs, "t")
	a.erase("saved_at_utc")
	b.erase("saved_at_utc")
	return "" if JSON.stringify(a) == JSON.stringify(b) else "a reloaded world went another way"


# --- from the player's exports -----------------------------------------------------------------

## Day 120, winter 15 13:31: Corwen, calling on Wren, flipped between beside her (tier 2)
## and his bed in Brackenford (tier 1, 150 tiles off) every game minute (0.44 as built:
## five flips in five minutes, then by chance he was set down for good). Now: away, an
## hour's walk at a time, promoted once at the bubble's edge, walks in and calls.
func export_corwen_comes_in_once() -> String:
	var w = _export(DAY120)
	if w == null:
		return "the export loads"
	var c = w.entities.get(168)
	if c == null or not String(c.name).begins_with("Corwen"):
		return "Corwen is entity 168"
	var pc = w.pc_entity()
	var t0: int = w.time
	var r := _watch(w, c, 4 * 60, func(): return not _events(w, "visit", t0).is_empty())
	var v := _events(w, "visit", t0)
	print("  export: Corwen %d tier changes, called %s" % [r.flips, Clock.describe(int(v[0].t), defs.config.calendar) if not v.is_empty() else "never"])
	if v.is_empty():
		return "Corwen should have called (at %s, tier %d)" % [c.pos, c.tier]
	if int(r.flips) > 2:
		return "%d tier changes: flickering" % r.flips
	if float(r.worst) > _r():
		return "promoted %.0f tiles from Wren" % r.worst
	return ""


func export_orrin_and_perrin_differ() -> String:
	for file in [DAY130, DAY120]:   # Perrin arrived between the two: day 120 holds the rest apart
		var w = _export(file)
		if w == null:
			return "%s loads" % file
		var orrin = _who(w, "Orrin")
		var perrin = _who(w, "Perrin")
		if orrin == null or perrin == null:
			if file == DAY130:
				return "Orrin and Perrin in %s" % file
			perrin = orrin
		var fo := TileArt.folk_look(orrin.id)
		var fp := TileArt.folk_look(perrin.id)
		if Pictures.cast_colour(w, defs, orrin) == "" or (perrin != orrin and Pictures.cast_colour(w, defs, perrin) != ""):
			return "Orrin keeps the map's colour, Perrin (a newcomer) is dyed"
		if perrin != orrin and fo.hair == fp.hair and fo.hair_block == fp.hair_block:
			return "same hair"
		if perrin != orrin and _img(Pictures.figure(w, defs, orrin)) == _img(Pictures.figure(w, defs, perrin)):
			return "Orrin and Perrin are drawn alike"
		var seen := {}
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.kind != "person" or not e.alive:
				continue
			var k := _img(Pictures.figure(w, defs, e))
			if seen.has(k):
				return "%s: %s looks just like %s" % [file, e.name, seen[k]]
			seen[k] = e.name
	return ""


## Winter 14: Aldith (Eastmere, ~190 tiles off) called on Wren at the ruin she was searching
## (170, 229) and told her of a trader at the east gate, aloud. Set up again from day 120:
## her home is too far to call from, and a call made anyway is given up while Wren is in
## the wilds; the trader at the far gate is quiet news.
func export_aldiths_call() -> String:
	var w = _export(DAY120)
	if w == null:
		return "the export loads"
	var a = w.entities.get(70)
	var pc = w.pc_entity()
	if a == null or a.name != "Aldith":
		return "Aldith is entity 70"
	var miles := _d(Kindness._home_middle(w, a), Kindness._home_middle(w, pc))
	if not Kindness._too_far_to_call(w, a, pc):
		return "Aldith's home is %.0f tiles from Wren's: too far to call" % miles
	pc.pos = Vector2i(170, 229)
	pc.action = null
	w.time = (w.time / Clock.DAY + 1) * Clock.DAY + 8 * Clock.HOUR
	a.ai["calling"] = {"from": w.time + Clock.HOUR, "until": w.time + 10 * Clock.HOUR, "met": false}
	var t0: int = w.time
	for m in 10 * 60:
		Sim.run(w, defs, 60)
		_feed(w, [pc])
	var v := _events(w, "visit", t0)
	print("  export: Aldith's home is %.0f tiles from Wren's; at the ruin: visits %d, given up %d" % [miles, v.size(), _events(w, "call_given_up", t0).size()])
	if not v.is_empty():
		return "Aldith walked out to the ruin"
	var trader := {}
	for it in a.ai.get("news", []):
		if String(it.k) == "trader":
			trader = it
	if not trader.is_empty() and News.matters(w, defs, pc, trader):
		return "word of %s at %s would still be said aloud" % [trader.get("nm", "a trader"), News.where(w, trader)]
	return ""
