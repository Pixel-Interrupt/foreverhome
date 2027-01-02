extends "res://tools/check_pious060.gd"
## 1.7 (prayer_by_god; sim/systems/worship.gd): whoever follows a god answers the call to prayer, surer the more devoted
## they are, and first of all at a shrine of that god. tests/test_prayer170.py runs it.
##   godot --headless --path game --script res://tools/check_prayer170.gd [-- --only name]

const Gods := preload("res://sim/systems/gods.gd")
const Skip := preload("res://sim/systems/skip.gd")
const CASES := ["the_anvils_folk_come", "surer_the_more_devoted", "each_to_their_own_gods_shrine", "nobody_called_no_call", "far_off_and_in_a_skip",
		"a_year_left_alone"]


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in CASES:
		if args.has("only") and String(args.only) != name:
			continue
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## `e` follows `g` ("" none) with favour `f`, and has no leaning to faith as a way of life.
func _follows(e, g: String, f := 0) -> void:
	e.ai[Gods.KEY] = {"g": g, "f": f, "n": 0, "d": 0}
	e.ai["traits"] = ["steady", "sociable"]
	_view(e, {"pious": 0.0})
	for n in e.needs:
		e.needs[n] = 90.0


## Home with a temple to the Green, and two of the household who follow the Anvil: what the designer's village was.
func _anvils(f := 70) -> Dictionary:
	var w := _world()
	var home := Places.home_id(w, w.pc_entity())
	var temple := _shrine(w, home, "green")
	_set_bent(w, home, {"pious": 0.0})
	for e in Places.members(w, home):
		_follows(e, "", 0)
	var folk := [_who(w, "Hale"), _who(w, "Tamsin")]
	for e in folk:
		_follows(e, "anvil", f)
	w.pc_entity().pos = Places.area(w, home).get_center() + Vector2i(0, 2)
	return {"w": w, "home": home, "temple": temple, "folk": folk}


## The day's gatherings: [[ids, whether at a house]].
func _day(t: Dictionary) -> Array:
	_to_prayer_day(t.w, t.home)
	var n := _events(t.w, "worshipped").size()
	for i in 12:
		Sim.run(t.w, defs, 600)
	return _events(t.w, "worshipped").slice(n).filter(func(ev): return String(ev.data.place) == t.home)


func the_anvils_folk_come() -> String:
	var t := _anvils()
	if t.temple.is_empty():
		return "no room for a temple"
	for e in t.folk:
		if Worship.chance(t.w, defs, e, t.home) > 0.0:
			return "they lean to faith as a way of life: nothing to see"
	var got := _day(t)
	if got.size() != 1 or not t.folk.all(func(e): return got[0].who.has(e.id)):
		return "two who follow the Anvil with a temple at home: %s; %s" % [got, t.folk.map(func(e): return [e.ai.get("goal"), e.pos])]
	for e in Places.members(t.w, t.home):
		if got[0].who.has(e.id) and Gods.of(e) == "" and e.id != t.w.pc:
			return "%s follows no god and came" % e.name
	if Gods.favour(t.folk[0]) <= 60:
		return "the prayer counts with their god: %d" % Gods.favour(t.folk[0])
	return _problems(t.w)


func surer_the_more_devoted() -> String:
	var w := _world()
	var e = _who(w, "Hale")
	var was := 0.0
	for f in [0, 25, 50, 75, 100]:
		_follows(e, "anvil", f)
		var p: float = Lazy.l("res://sim/systems/worship.gd").pull(defs, e)
		print("   favour %d: %.3f" % [f, p])
		if p <= was:
			return "no surer with %d favour" % f
		was = p
	var t := _anvils()
	_follows(t.folk[1], "anvil", 0)
	t.folk[1].needs["food"] = 20.0   # (little devoted, and hungry)
	_to_prayer_day(t.w, t.home, 1)
	Sim.run(t.w, defs, 120)
	var W = Lazy.l("res://sim/systems/worship.gd")
	var a: Dictionary = W.option(t.w, defs, t.folk[0])
	var b: Dictionary = W.option(t.w, defs, t.folk[1])
	if a.is_empty() or b.is_empty() or float(a.score) <= 0.4 or float(b.score) >= 0.35:
		return "called, they should weigh it by their devotion: %s, %s" % [a, b]
	return ""


func each_to_their_own_gods_shrine() -> String:
	var t := _anvils()
	var own := _shrine(t.w, t.home, "anvil", "god_sticks")
	if own.is_empty():
		return "no room for a second shrine"
	var others := Places.members(t.w, t.home).filter(func(e): return e.id != t.w.pc and not t.folk.has(e))
	if not others.is_empty():
		_follows(others[0], "mender", 80)   # (no shrine of theirs: to the temple)
	Gods.set_god(t.w, defs, t.w.pc_entity(), "anvil")
	var n := _events(t.w, "prayer_called").size()
	_to_prayer_day(t.w, t.home, 1)
	Sim.run(t.w, defs, 120)
	var to := {}
	for e in t.folk + others.slice(0, 1):
		to[e.id] = Vector2i(int(e.ai.get("pray_call", {}).get("x", -1)), int(e.ai.get("pray_call", {}).get("y", -1)))
	var at_own := Vector2i(int(own.pos[0]), int(own.pos[1]))
	if to[t.folk[0].id] != at_own or to[t.folk[1].id] != at_own or (not others.is_empty() and to[others[0].id] != Vector2i(int(t.temple.pos[0]), int(t.temple.pos[1]))):
		return "called to %s: the Anvil's shrine is at %s, the temple at %s" % [to, own.pos, t.temple.pos]
	var got := _day(t)
	var called := _events(t.w, "prayer_called").slice(n)
	if called.is_empty() or int(called[0].data.get("s", -2)) != int(own.id):
		return "the player, the Anvil's too, is called to %s, not %d" % [called, own.id]
	print("   the player is told they gather %s" % Worship.where_words(t.w, defs, t.home, int(called[0].data.s)))
	var mine := got.filter(func(ev): return ev.who.has(t.folk[0].id))
	if mine.is_empty() or not mine[0].who.has(t.folk[1].id):
		return "the Anvil's two didn't keep it together: %s" % [got]
	var at := Rect2i(int(own.pos[0]), int(own.pos[1]), 1, 1).grow(int(Worship.cfg(defs).reach))
	if not at.has_point(t.folk[0].pos) and not at.grow(6).has_point(t.folk[0].pos):
		return "Hale is nowhere near it: %s, %s" % [t.folk[0].pos, own.pos]
	return _problems(t.w)


func nobody_called_no_call() -> String:
	var t := _anvils()
	for e in t.folk:
		_follows(e, "", 0)
	_day(t)
	return "" if _events(t.w, "prayer_called").is_empty() else "the call goes out, and nobody will come"


func far_off_and_in_a_skip() -> String:
	var w := _world()
	var folk := _folk(w, "brackenford", 4, ["steady"], "", "Anv")
	for k in 4:
		_follows(folk[k], "anvil", 0 if k == 3 else 90)
	_set_bent(w, "brackenford", {"pious": 0.0})
	Lazy.l("res://sim/systems/tier3.gd").lift_all(w, defs)
	w.skipping = true
	for d in 7:
		Chronicle.day(w, defs)
	w.skipping = false
	for k in 3:
		if Worship.quarters(folk[k]) < 4:
			return "a devoted follower didn't keep the day: %s" % [folk[k].ai.get(Worship.KEY)]
	return ""


## A made world left alone for a year, with the gods' pull and without: what it does to everyone, and what it costs.
func a_year_left_alone() -> String:
	var out := []
	for on in [false, true]:
		var w := _world()
		var c: Dictionary = defs.config.worship
		var was = c.get("god_pull", 0.0)
		var wf = c.get("god_pull_favour", 0.0)
		if not on:
			c["god_pull"] = 0.0
			c["god_pull_favour"] = 0.0
		Skip.begin(w, defs)
		var t0 := Time.get_ticks_usec()
		Skip.run(w, defs, Clock.year_days(defs.config.calendar))
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		Skip.finish(w, defs, 1)
		c["god_pull"] = was
		c["god_pull_favour"] = wf
		var n := 0
		var mood := 0.0
		var bel := 0.0
		var kept := 0
		var faithful := 0
		for e in w.living_people():
			n += 1
			mood += float(e.mood) if e.get("mood") != null else 0.0
			bel += float(e.needs.get("belonging", 0.0))
			kept += 1 if Worship.kept(w, defs, e) > 0.0 else 0
			faithful += 1 if Gods.of(e) != "" else 0
		out.append([kept, n])
		print("   %s: %d people, %d follow a god, %d kept the last day of prayer; mood %.1f, belonging %.1f; %.0f ms for the year" % ["with it" if on else "without", n, faithful, kept, mood / n, bel / n, ms])

		Sim.run(w, defs, 3 * Clock.DAY)
		var bad := _problems(w)
		if bad != "":
			return bad
	return "" if float(out[1][0]) / out[1][1] > float(out[0][0]) / out[0][1] else "no more of them keep it: %s" % [out]
