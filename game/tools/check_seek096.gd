extends SceneTree
## 0.96: Seek a teacher (sim/systems/seek.gd), a band trip whose `to` is a taught skill: the band heads
## for a village someone at home has heard has a teacher of it (else asks village to village), works
## for it while the leader is taught, and comes home with the skill, which the leader then passes on.
## tests/test_seek096.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those; `--playtest <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Seek := preload("res://sim/systems/seek.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const UTC := "2026-12-20T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["the_skills_and_where", "a_player_led_seek", "asking_round", "a_reload_mid_trip_goes_on_the_same",
			"an_npc_village_sends_a_seeker", "far_and_skipped_seekers", "the_designers_world"]:
		if only.size() > 0 and not name in only:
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
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	var yr := Clock.year_seconds(defs.config.calendar)
	w.pc_entity().born = w.time - 25 * yr
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == kind:
			return w.events[i]
	return {}


func _count(w: World, kind: String) -> int:
	var n := 0
	for ev in w.events:
		if String(ev.kind) == kind:
			n += 1
	return n


func _move(w: World, e, at: Vector2i) -> void:
	e.action = null
	e.pos = at
	if e.id == w.pc:
		Tiers.update(w, defs)


func _fed(w: World, people: Array) -> void:
	for e in people:
		for id in defs.ids("needs"):
			if e.needs.has(id):
				e.needs[id] = maxf(float(e.needs[id]), 80.0)


func _housemates(w: World) -> Array:
	var pc = w.pc_entity()
	return Places.members(w, Places.home_id(w, pc)).filter(func(e): return e != pc and e.kind == "person" and Trouble._grown(w, defs, e))


func _row(rows: Array, sk: String) -> Dictionary:
	for r in rows:
		if String(r.to) == sk:
			return r
	return {}


## Nobody of `folk` has heard of `t`: no regard either way, no bond, no word of a deed.
func _forget(w: World, folk: Array, t) -> void:
	for f in folk:
		w.opinions.erase(Vector2i(f.id, t.id))
		for b in Social.bonds_between(w, f.id, t.id):
			w.bonds.erase(b)
		var keep := []
		for it in f.ai.get("news", []):
			if int(it.get("a", -1)) != t.id:
				keep.append(it)
		f.ai["news"] = keep
	w.touch_bonds()


func _teacher(w: World, sk: String, but := ""):
	var ts := Seek.teachers(w, defs, sk, but)
	return ts[0] if not ts.is_empty() else null


# --- scenarios ------------------------------------------------------------------------------------

## The trip sheet's rows: a taught skill a row, never one the leader has or someone at home knows;
## heard of, the teacher's village; the words of the kind.
func the_skills_and_where() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var rows := Trip.targets(w, defs, pc, "seek")
	if rows.is_empty():
		return "a fresh world should have skills to seek"
	var home := Places.home_id(w, pc)
	for r in rows:
		if pc.skills.has(String(r.to)):
			return "%s is known already" % r.to
		if Places.members(w, home).any(func(m): return float(m.skills.get(String(r.to), 0.0)) >= 1.0):
			return "someone at home knows %s: ask them" % r.to
	var sm := _row(rows, "smithing")
	var orrin = _teacher(w, "smithing", home)
	if sm.is_empty() or orrin == null:
		return "smithing should be on the list (Orrin teaches it): %s" % [rows]
	print("  (rows: %s)" % [rows.map(func(r): return "%s→%s%s" % [r.to, r.nm, " (heard)" if int(r.hd) == 1 else ""])])
	if int(sm.hd) == 1 and String(sm.pl) != Places.home_id(w, orrin):
		return "heard of, the row heads for the teacher's village: %s" % [sm]
	if Trip.kind_words("seek") != "a search for a teacher":
		return "the kind's words"
	return ""


## The player sets out with a housemate to learn smithing, leaving the steadiest in charge; at the
## teacher's village the housemate gathers for its stores, the village warms to the player, the player
## is taught by Requests' teach, the trip ends learned, the band home; at home a villager learns it
## from the player's evening lessons.
func a_player_led_seek() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var mates := _housemates(w)
	if mates.size() < 2:
		return "two grown housemates"
	var why := _go(w, {"type": "trip_set", "k": "seek", "to": "smithing"})
	if why != "":
		return "trip_set: " + why
	var g = Trip.band_of(w, pc)
	var tr: Dictionary = Trip.state(g)
	var pl := String(tr.get("pl", ""))
	var orrin = _teacher(w, "smithing", home)
	if pl == "" or (int(tr.get("hd", 0)) == 1 and pl != Places.home_id(w, orrin)):
		return "the trip heads for the teacher's village: %s" % [tr]
	var mate = mates[0]
	Trip.add_member(w, defs, g, mate)
	_move(w, mate, pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos)
	var stays: Array = Trip.stand_in_choices(w, defs, pc, [mate])
	why = _go(w, {"type": "set_out", "stand_in": stays[0].id if not stays.is_empty() else -1})
	if why != "":
		return "set_out: " + why
	var heads := Trip.heads_home(w, defs, pc)
	if heads and int(tr.get("si", -1)) < 0:
		return "a head leaving with a band leaves a stand-in"
	# (walked there: set down beside the spot, the follower with them)
	var spot := Vector2i(int(tr.x), int(tr.y))
	var hops := 0
	while String(tr.get("stage", "")) != "there" and hops < 6 and Trip.is_trip(g) and g.alive:
		spot = Vector2i(int(tr.x), int(tr.y))
		_move(w, pc, spot)
		_move(w, mate, Places.free_beside(w, Rect2i(spot, Vector2i.ONE), spot))
		Sim.run(w, defs, 60)
		hops += 1
	if not Trip.is_trip(g) or not g.alive or String(tr.get("stage", "")) != "there":
		return "the band should be there, at a teacher's: %s / %s" % [tr, _last(w, "trip_over").get("data", {})]
	var t = w.entities[int(tr.tch)]
	if not t.skills.has("smithing") or Places.home_id(w, t) != String(tr.pl):
		return "the teacher teaches smithing at the village: %s" % t.name
	var there := _last(w, "trip_there")
	if String(there.get("data", {}).get("k", "")) != "seek":
		return "a trip_there for the seek: %s" % [there]
	print("  (" + EventText.told(there, w, defs) + ")")
	var regard0 := Social.opinion(w, t.id, pc.id)
	var store0 := 0
	for s in Places.stores(w, defs, Places.area(w, String(tr.pl))):
		for st in s.storage:
			store0 += int(st.qty)
	# two days: the follower gathers near the player, hands it over each hour; the day's thanks at midnight
	for h in 48:
		_fed(w, [pc, mate])
		Sim.run(w, defs, Clock.HOUR)
		if not Trip.is_trip(g) or not g.alive:
			return "the trip ended early: %s" % [_last(w, "trip_over").get("data", {})]
	var store1 := 0
	for s in Places.stores(w, defs, Places.area(w, String(tr.pl))):
		for st in s.storage:
			store1 += int(st.qty)
	var regard1 := Social.opinion(w, t.id, pc.id)
	print("  (two days there: the host's stores %d -> %d, %s's regard for you %.1f -> %.1f, hands lent %d)" % [store0, store1, t.name, regard0, regard1, _count(w, "lent_a_hand")])
	if _count(w, "lent_a_hand") == 0 or regard1 <= regard0:
		return "the band's work should be thanked and warm the teacher to the leader"
	# the lessons: a friend's, by the existing request
	w.opinions[Vector2i(t.id, pc.id)] = maxf(regard1, 40.0)
	if Social.bonds_between(w, t.id, pc.id, "friend").is_empty():
		Social.form(w, "friend", t.id, pc.id)
	_move(w, pc, t.pos + Vector2i(1, 0) if w.map.walkable(t.pos + Vector2i(1, 0)) else t.pos + Vector2i(-1, 0))
	t.action = null
	why = _go(w, {"type": "ask", "of": t.id, "request": "teach:smithing"})
	for again in 5:   # (a friend's "another time" is a roll: ask again, as check_people does)
		if t.ai.has("commit") or why != "":
			break
		t.action = null
		why = _go(w, {"type": "ask", "of": t.id, "request": "teach:smithing"})
	if not t.ai.has("commit"):
		return "%s should agree to teach (%s)" % [t.name, why]
	pc.learning["smithing"] = defs.get_def("skills", "smithing").teaching_hours_to_unlock - 0.05
	for m in 120:
		_fed(w, [pc])
		Sim.run(w, defs, 60)
		if not Trip.is_trip(g) or not g.alive:
			break
	if not pc.skills.has("smithing"):
		return "the player should have learned smithing: %s" % [pc.learning]
	var over := _last(w, "trip_over")
	if String(over.get("data", {}).get("outcome", "")) != "learned" or String(over.data.get("sk", "")) != "smithing":
		return "the trip ends learned: %s" % [over]
	print("  (" + EventText.told(over, w, defs) + ")")
	if not "smithing" in pc.ai.get("brought", []):
		return "the player brings the skill home"
	if mate.ai.has("follow") or Trip.band_of(w, mate) != null:
		return "the band went home"
	# home: 1.1 (no_sleep_lessons): no villager learns it from the player unasked. The player teaches a
	# brought skill by offering or being asked, at Tutor.TEACH_LEVEL like any other (0.96 had an evening's
	# lore, Fellowship._pc_lore, gone now).
	_move(w, pc, Places.area(w, home).get_center())
	var student = null
	for m in _housemates(w):
		if not m.skills.has("smithing"):
			student = m
			break
	if student == null:
		return "nobody at home to teach"
	student.learning["smithing"] = defs.get_def("skills", "smithing").teaching_hours_to_unlock - 1.0
	var n0 := w.events.size()
	for days in 40:
		Fellowship.day(w, defs)
		w.time += Clock.DAY
	for k in range(n0, w.events.size()):
		var ev = w.events[k]
		if String(ev.kind) == "taught" and int(ev.who[0]) == pc.id:
			return "the player gave a lesson unasked: %s" % [ev]
	if _housemates(w).any(func(m): return m.skills.has("smithing")):
		return "a villager learned smithing from the player in their sleep"
	if Fellowship.brought_alone(w, pc) != ["smithing"]:
		return "the player alone of home knows it: %s" % [Fellowship.brought_alone(w, pc)]
	Sim.run(w, defs, Tier3.UPDATE_EVERY * 60)   # (1.6.2: the forty days went by with nobody living them: the places near the player's home come near at the tiers' next look)
	return _problems(w)


## Nobody at home has heard of a teacher: the band asks at the nearest village, is sent on (or goes on),
## and reaches the teacher's village.
func asking_round() -> String:
	for variant in ["sent", "on"]:
		var w := _world()
		var pc = w.pc_entity()
		var home := Places.home_id(w, pc)
		var orrin = _teacher(w, "smithing", home)
		if orrin == null:
			return "someone should teach smithing"
		_forget(w, Seek.home_folk(w, pc), orrin)
		var row := _row(Trip.targets(w, defs, pc, "seek"), "smithing")
		if row.is_empty() or int(row.hd) != 0:
			return "nobody at home has heard: the row asks around: %s" % [row]
		if String(row.pl) == Places.home_id(w, orrin):
			return "this world's nearest village to the homestead should not be the smith's"
		var first := String(row.pl)
		if variant == "sent":   # (the first village asked knows Orrin)
			w.opinions[Vector2i(Places.members(w, first)[0].id, orrin.id)] = 20.0
		else:
			_forget(w, Places.members(w, first), orrin)
		if _go(w, {"type": "trip_set", "k": "seek", "to": "smithing"}) != "":
			return "trip_set"
		if _go(w, {"type": "set_out"}) != "":
			return "set_out"
		var g = Trip.band_of(w, pc)
		var tr: Dictionary = Trip.state(g)
		var hops := 0
		var seen := []
		while String(tr.get("stage", "")) != "there" and hops < 10 and Trip.is_trip(g) and g.alive:
			seen.append(String(tr.pl))
			_move(w, pc, Vector2i(int(tr.x), int(tr.y)))
			Sim.run(w, defs, 60)
			hops += 1
		if not Trip.is_trip(g) or String(tr.get("stage", "")) != "there" or int(tr.get("tch", -1)) != orrin.id:
			return "the band should reach %s at %s: %s (asked %s)" % [orrin.name, Places.home_id(w, orrin), tr, seen]
		var on := _last(w, "seek_on")
		if seen.size() < 2 or on.is_empty() or String(on.data.from) != first or String(on.data.how) != variant:
			return "asked at %s first, then %s on (%s): %s" % [first, variant, seen, on]
		print("  (" + EventText.told(on, w, defs) + ")")
		if _problems(w) != "":
			return _problems(w)
	return ""


## Saved mid-trip and loaded, the band goes on the same.
func a_reload_mid_trip_goes_on_the_same() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var mate = _housemates(w)[0]
	_go(w, {"type": "trip_set", "k": "seek", "to": "smithing"})
	var g = Trip.band_of(w, pc)
	Trip.add_member(w, defs, g, mate)
	_go(w, {"type": "set_out"})
	var tr: Dictionary = Trip.state(g)
	_move(w, pc, Vector2i(int(tr.x), int(tr.y)))
	_move(w, mate, Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos))
	Sim.run(w, defs, 60)
	Sim.run(w, defs, 3 * Clock.HOUR)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	Sim.run(w, defs, 5 * Clock.HOUR)
	Sim.run(w2, defs, 5 * Clock.HOUR)
	var a: Dictionary = Codec.to_dict(w, defs, "t")
	var b: Dictionary = Codec.to_dict(w2, defs, "t")
	a.erase("saved_at_utc")
	b.erase("saved_at_utc")
	if Codec.to_json(a) != Codec.to_json(b):
		var ta: Dictionary = Trip.state(w.entities[g.id]) if w.entities.has(g.id) else {}
		var tb: Dictionary = Trip.state(w2.entities[g.id]) if w2.entities.has(g.id) else {}
		return "the reloaded world went another way (trip %s vs %s)" % [ta, tb]
	return ""


## A village with someone sick and no healer sends a seeker (an NPC, a real band in the hourly tier),
## who finds a teacher of medicine, is taught, and comes home with it; word of it is told.
func an_npc_village_sends_a_seeker() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var vil := "brackenford"
	var folk: Array = Places.members(w, vil)
	for m in folk:
		m.skills.erase("medicine")
		m.learning.erase("medicine")
	var sick = null
	for m in folk:
		if m.kind == "person" and Trouble._grown(w, defs, m):
			Disease.fall_ill(w, defs, m, "fever")
			if not m.conditions.is_empty():
				sick = m
				break
	if sick == null:
		return "someone of Brackenford falls ill"
	if Seek.need_of(w, defs, vil) != "medicine":
		return "Brackenford, sick and with no healer, needs medicine: %s" % Seek.need_of(w, defs, vil)
	_move(w, pc, Vector2i(5, 5))   # (the player away: the hourly tier)
	var l = null
	var d0 := Clock.day(w.time)
	for d in 90:
		if sick.alive and Disease.treatable(w, defs, sick).is_empty():   # (kept freshly ill: the need stands)
			sick.conditions.clear()
			Disease.fall_ill(w, defs, sick, "fever")
		l = Seek.npc_day(w, defs)
		if l != null and Places.home_id(w, l) != vil:   # (another village's need came first: called off, this follows Brackenford's)
			var og = Trip.band_of(w, l)
			if og != null:
				Trip.finish(w, defs, og, "called_off")
			l.ai.erase("seek_far")
			Seek._drop_far(w, l.id)
			Trip._home(w).ai.erase("seek_npc")
			l = null
		if l != null:
			break
		w.time += Clock.DAY
	if l == null:
		return "a seeker should set out within 90 days (need %s, seeker %s)" % [Seek.need_of(w, defs, vil), Seek.seeker_of(w, defs, vil)]
	if Places.home_id(w, l) != vil:
		# (another village's need came first: fine, but this scenario follows Brackenford's)
		return "the seeker should be of Brackenford: %s of %s" % [l.name, Places.home_id(w, l)]
	print("  (%s set out on day %d)" % [l.name, Clock.day(w.time) - d0])
	if Seek.npc_day(w, defs) != null:
		return "one NPC seeker out at a time"
	var g = Trip.band_of(w, l)
	var tr: Dictionary = Trip.state(g) if g != null else {}
	if g == null or String(tr.get("k", "")) != "seek" or String(tr.to) != "medicine":
		return "a seeking band out for medicine: %s" % [tr]
	var out := _last(w, "trip_out")
	print("  (" + EventText.told(out, w, defs) + ")")
	var t = null
	for h in 72:   # (the hourly tier walks them there)
		_fed(w, [l] + Trip._following(w, l))
		l.conditions.clear()
		Sim.run(w, defs, Clock.HOUR)
		if Trip.band_of(w, l) == null or String(tr.get("stage", "")) == "there":
			break
	if String(tr.get("stage", "")) != "there":
		return "the seeker should reach a teacher's village within three days: %s" % [tr]
	t = w.entities.get(int(tr.get("tch", -1)))
	print("  (there at %s, %s teaching; regard %.1f)" % [tr.pl, t.name, Social.opinion(w, t.id, l.id)])
	for d in Seek.SEEK_DAYS:   # (then a day at a time: Seek.day is their days there away from the eyes)
		w.time += Clock.DAY
		_fed(w, [l] + Trip._following(w, l))
		Seek.day(w, defs)
		if Trip.band_of(w, l) == null:
			break
	var over := _last(w, "trip_over")
	print("  (" + EventText.told(over, w, defs) + ")")
	if not l.skills.has("medicine") or String(over.get("data", {}).get("outcome", "")) != "learned":
		return "%s should come home with medicine: %s; regard of the teacher %s" % [l.name, over.get("data", {}), Social.opinion(w, t.id, l.id) if t != null else "?"]
	if not "medicine" in l.ai.get("brought", []) or Fellowship._lore_mult(w, defs, l, Places.members(w, vil)) < Fellowship.LORE_MULT:
		return "the skill brought home is lore at home"
	return _problems(w)


## A seeker of a far village (tier 3) or in a skip is settled by the numbers: in a skip at once; far,
## the result landing days later.
func far_and_skipped_seekers() -> String:
	var w := _world()
	var vil := "brackenford"
	for m in Places.members(w, vil):
		m.skills.erase("medicine")
	var l = Seek.seeker_of(w, defs, vil)
	if l == null:
		return "a seeker of Brackenford"
	var r := Seek.reckon(w, defs, l, "medicine", 1)
	print("  (reckoned: %s)" % [r])
	if not r.has("pl"):
		return "the reckoning finds a teacher's village"
	if not Seek.settle_far(w, defs, l, "medicine"):
		return "settle_far"
	if not l.ai.has("seek_far") or Seek.npc_day(w, defs) != null:
		return "the far seeker is away and none other sets out meanwhile"
	var back := int(l.ai.seek_far.back)
	var ok := int(l.ai.seek_far.ok) == 1
	w.time = back - Clock.HOUR
	Seek.far_due(w, defs)
	if not l.ai.has("seek_far"):
		return "not before it is due"
	w.time = back
	Seek.far_due(w, defs)
	if l.ai.has("seek_far"):
		return "due, it lands"
	var over := _last(w, "trip_over")
	print("  (" + EventText.told(over, w, defs) + ")")
	if ok != l.skills.has("medicine"):
		return "the reckoning's verdict lands: %s, medicine %s" % [ok, l.skills.has("medicine")]
	# a skip: at once
	var w2 := _world()
	for m in Places.members(w2, vil):
		m.skills.erase("medicine")
	var l2 = Seek.seeker_of(w2, defs, vil)
	w2.skipping = true
	Seek.settle_far(w2, defs, l2, "medicine")
	w2.skipping = false
	if l2.ai.has("seek_far") or _last(w2, "trip_over").is_empty():
		return "in a skip it lands at once"
	# a band out when a skip begins is settled by the numbers, home
	var w3 := _world()
	var pc = w3.pc_entity()
	var b = Seek.seeker_of(w3, defs, vil)
	b.skills.erase("medicine")
	for m in Places.members(w3, vil):
		m.skills.erase("medicine")
	if not Seek.start_npc(w3, defs, b, "medicine"):
		return "start_npc"
	Trip.settle_all(w3, defs)
	if Trip.band_of(w3, b) != null:
		return "a skip settles the seeking band"
	print("  (skipped: %s)" % EventText.told(_last(w3, "trip_over"), w3, defs))
	return ""


## The designer's world: from Isolation, Oaksinging is found at Wilmot of Sedgeham, by word at home or,
## nobody having heard of him, by asking round; the world loads, and runs with a seeking band out.
func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var raw = JSON.parse_string(f.get_as_text())
	for round in 2:
		var r := Codec.from_dict(raw.duplicate(true), defs)
		if r.world == null:
			return "didn't load: %s" % [r.error]
		var w: World = r.world
		w._defs = defs
		var before := Invariants.check(w, defs).size()
		var pc = w.pc_entity()
		var home := Places.home_id(w, pc)
		if pc.skills.has("oaksinging"):   # (the designer's later worlds: an oaksinger now, so nobody is sought for it)
			if not _row(Trip.targets(w, defs, pc, "seek"), "oaksinging").is_empty():
				return "an oaksinger shouldn't be offered a search for a teacher of it"
			print("  (an oaksinger already: not on the list, as it should be)")
			return "" if Invariants.check(w, defs).size() <= before else "invariants: %d -> %d" % [before, Invariants.check(w, defs).size()]
		# 1.3: the teacher is whoever teaches it on this world, Wilmot of Sedgeham first where he is (the
		# designer's newest world became another land when they began again)
		var wil = null
		var teachers: Array = Seek.teachers(w, defs, "oaksinging", home)
		var tch_ids := []
		for t in teachers:
			tch_ids.append(int(t.id))
			if wil == null or t.name == "Wilmot":
				wil = t
		if wil == null:
			print("  (nobody on this world teaches Oaksinging: nothing to seek)")
			return "" if Invariants.check(w, defs).size() <= before else "invariants: %d -> %d" % [before, Invariants.check(w, defs).size()]
		if round == 1:
			for t in teachers:
				_forget(w, Seek.home_folk(w, pc), t)
		var row := _row(Trip.targets(w, defs, pc, "seek"), "oaksinging")
		print("  (%s, from %s: %s)" % ["nobody at home having heard" if round == 1 else "as it is", Places.label(w, home), row])
		if row.is_empty():
			return "Oaksinging should be on the list"
		if _go(w, {"type": "trip_set", "k": "seek", "to": "oaksinging"}) != "":
			return "trip_set"
		var g = Trip.band_of(w, pc)
		var tr: Dictionary = Trip.state(g)
		var mates := _housemates(w)
		var mabel = null
		for m in mates:
			if m.name == "Mabel":
				mabel = m
		var going := mates.filter(func(m): return m != mabel).slice(0, 1)
		for m in going:
			Trip.add_member(w, defs, g, m)
			_move(w, m, Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos))
		var why := _go(w, {"type": "set_out", "stand_in": mabel.id if mabel != null else -1})
		if why != "":
			return "set_out: " + why
		print("  (%s of Isolation: %s; going: %s; heads it: %s; in charge: %s)" % [mates.size(), mates.map(func(m): return m.name), going.map(func(m): return m.name),
				Trip.heads_home(w, defs, pc), w.entities[int(tr.si)].name if int(tr.get("si", -1)) >= 0 else "nobody"])
		if mabel != null and Trip.heads_home(w, defs, pc) and int(tr.get("si", -1)) != mabel.id:
			return "Mabel, picked, minds Isolation"
		var since := w.events.size()
		var asked := []
		var hops := 0
		while String(tr.get("stage", "")) != "there" and hops < 12 and Trip.is_trip(g) and g.alive:
			asked.append(String(tr.pl))
			_move(w, pc, Vector2i(int(tr.x), int(tr.y)))
			for m in Trip._following(w, pc):
				_move(w, m, Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos))
			Sim.run(w, defs, 60)
			hops += 1
		if not Trip.is_trip(g) or not int(tr.get("tch", -1)) in tch_ids:
			return "the band should reach a teacher of Oaksinging (%s): %s (asked at %s)" % [", ".join(teachers.map(func(t): return t.name)), tr, asked]
		wil = w.entities[int(tr.tch)]   # (the one they reached)
		print("  (asked at %s; %s at %s, %s)" % [asked.map(func(p): return Places.label(w, p)), wil.name, Places.label(w, String(tr.pl)), wil.pos])
		for ev in w.events.slice(since):
			if String(ev.kind) in ["seek_on", "trip_there"]:
				print("    " + EventText.told(ev, w, defs))
		Sim.run(w, defs, 3 * Clock.HOUR)
		var after := Invariants.check(w, defs)
		if after.size() > before:
			return "new invariant problems: %s" % [after]
		var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
		if r2.world == null:
			return "didn't round-trip"
	return ""
