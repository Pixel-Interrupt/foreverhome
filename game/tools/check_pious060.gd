extends SceneTree
## 0.60: the pious, and every bent its place (sim/systems/worship.gd, sim/systems/bent.gd). Faith
## is a theme like the others (the devout trait, the aim to keep the faith, the day of prayer kept
## lately); a village keeps one day a week; on it the faithful who are free walk to its best god
## shrine (0.87: the chapel taken out; or the green), stand there an hour and a half and keep it together: belonging that needs no
## friends, regard between them, a tie to home; the same away from the player, in tier 3 and in the
## day step; the player joins in, and prays alone any day at a shrine of their god; a village of
## faith with none raises a god's shrine; word
## of it gets about; nothing draws world.rng, nothing runs at night; it saves and loads.
## And the other bents' own (0.60): the woods live on less, stone and iron make finer gear.
## tests/test_pious060.py runs it.
##   godot --headless --path game --script res://tools/check_pious060.gd -- --fixtures /abs/fixtures/saves [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Worship := preload("res://sim/systems/worship.gd")
const EventText := preload("res://view/event_text.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-28T00:00:00Z"

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	fixtures = String(args.get("fixtures", ""))
	var failed := 0
	var names := ["faith_is_a_theme", "the_devout_turn_a_village", "one_day_in_seven", "the_bubble_walks_to_the_shrine",
			"away_they_keep_it_too", "the_day_step_keeps_it", "belonging_without_friends", "it_fades",
			"the_player_prays_and_joins", "a_village_of_faith_raises_a_shrine", "the_aim_to_keep_the_faith",
			"it_holds_them_at_home", "word_of_it_gets_about", "no_draws_and_nothing_at_night",
			"the_woods_live_on_less", "stone_and_iron_make_finer_gear",
			"it_saves_and_loads", "old_worlds_load", "the_player_hears_the_call"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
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
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != "spring":
		w.time += Clock.DAY
	return w


func _pe(w: World, pid: String):
	return w.entities[int(w.place_ids[pid])]


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _folk(w: World, pid: String, n: int, traits: Array, aim := "", tag := "Folk") -> Array:
	var out := []
	var y := Clock.year_seconds(defs.config.calendar)
	for i in n:
		var e = Chronicle._new_adult(w, defs, "%s %s %d" % [tag, pid, i], w.time - (30 + i % 7) * y, pid)
		e.ai["traits"] = traits.duplicate()
		if aim != "":
			e.ai["aim"] = {"id": aim, "skill": "", "since": w.time}
		out.append(e)
	return out


func _set_bent(w: World, pid: String, mix: Dictionary) -> void:
	var out := {}
	var rest := 1.0
	for th in mix:
		rest -= float(mix[th])
	var others: Array = Bent.ids(defs).filter(func(t): return not mix.has(t))
	for th in Bent.ids(defs):
		out[th] = float(mix[th]) if mix.has(th) else rest / float(maxi(1, others.size()))
	_pe(w, pid).ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1


func _view(e, mix: Dictionary) -> void:
	var out := {}
	var rest := 1.0
	for th in mix:
		rest -= float(mix[th])
	var others: Array = Bent.ids(defs).filter(func(t): return not mix.has(t))
	for th in Bent.ids(defs):
		out[th] = float(mix[th]) if mix.has(th) else rest / float(maxi(1, others.size()))
	e.ai[Bent.VIEW] = Bent._thousandths(out)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## The world's clock moved on to the morning of `pid`'s next day of prayer, `before` minutes
## ahead of its call.
func _to_prayer_day(w: World, pid: String, before := 5) -> void:
	while not Worship.is_day(w, defs, pid):
		w.time += Clock.DAY
	w.time = Clock.day(w.time) * Clock.DAY + (Worship.call_minute(defs, pid) - before) * 60


## 0.87 (the chapel taken out): a god's temple at `pid` (the house of prayer worth the most), to `god`.
func _shrine(w: World, pid: String, god := "green", type := "god_temple") -> Dictionary:
	var at := Priorities.site_for(w, defs, Places.area(w, pid), type)
	if at.x < 0:
		return {}
	var s: Dictionary = w.add_structure(defs, type, at)
	s["god"] = god
	return s


func _pious(w: World, people: Array) -> void:
	for e in people:
		e.ai["traits"] = ["devout", "caring"]
		_view(e, {"pious": 0.4})


# --- the checks -------------------------------------------------------------------------------

func faith_is_a_theme() -> String:
	if not Bent.ids(defs).has("pious"):
		return "a theme of faith (pious) in themes.json"
	if Lazy.l("res://sim/systems/traits.gd").def_of(defs, "devout").is_empty():
		return "the devout trait"
	if not defs.has("goals", "faith") or Bent.aim_theme(defs, {"id": "faith"}) != "pious":
		return "the aim to keep the faith, of the pious theme"
	if defs.has("structures", "chapel") or not "god_sticks" in Bent.theme(defs, "pious").get("buildings", []):
		return "the chapel gone, a god's sticks the theme's building"
	var w := _world()
	var e = _folk(w, "brackenford", 1, ["devout", "steady"], "faith")[0]
	var v := Bent.view(w, defs, e)
	var even := 1.0 / float(Bent.ids(defs).size())
	if float(v.get("pious", 0.0)) < 2.0 * even:
		return "a devout soul who lives to keep the faith leans to it: %s" % [v]
	var e2 = _folk(w, "brackenford", 1, ["bold", "ambitious"], "warrior")[0]
	var v2 := Bent.view(w, defs, e2)
	if float(v2.get("pious", 0.0)) > 0.001:
		return "a bold, ambitious fighter doesn't: %.3f" % float(v2.get("pious", 0.0))
	e2.ai[Worship.KEY] = {"d": Clock.day(w.time), "v": 100, "n": 4, "w": 0}
	var v3 := Bent.view(w, defs, e2)
	if float(v3.get("pious", 0.0)) <= 0.0:
		return "keeping the day of prayer turns anyone a little toward faith: %s" % [v3]
	print("  devout and steady, keeping the faith: pious %.2f of the view; a fighter who kept the day %.3f" % [float(v.pious), float(v3.pious)])
	return ""


func the_devout_turn_a_village() -> String:
	var w := _world()
	var folk := _folk(w, "brackenford", 6, ["devout", "caring"], "faith", "Devout")
	Bent.day(w, defs)
	for d in 60:
		w.time += Clock.DAY
		Bent.day(w, defs)
	var top: Array = Bent.top(w, defs, "brackenford", 1)
	if top.is_empty() or String(top[0]) != "pious":
		return "six devout among eight make Brackenford a village of faith: %s" % [Bent.shares(w, "brackenford")]
	var wk := Bent.effect(w, defs, "brackenford", "worship")
	if wk < 0.5:
		return "its day of prayer is strong: %.2f" % wk
	var p_dev := Worship.chance(w, defs, folk[0], "brackenford")
	var p_orrin := Worship.chance(w, defs, _who(w, "Orrin"), "brackenford")
	if p_dev <= p_orrin or p_orrin <= 0.0:
		return "the devout come more often than Orrin, who comes too in a village of faith: %.2f, %.2f" % [p_dev, p_orrin]
	if not "faithful" in Bent.folk_words(w, defs, "brackenford"):
		return "its ways are said: %s" % Bent.words(w, defs, "brackenford")
	print("  Brackenford: %s; worship %.2f; the devout come %.0f%% of weeks, Orrin %.0f%%" % [Bent.words(w, defs, "brackenford"), wk, 100.0 * p_dev, 100.0 * p_orrin])
	return ""


func one_day_in_seven() -> String:
	var w := _world()
	var days := 0
	for d in 70:
		if Worship.is_day(w, defs, "brackenford", Clock.day(w.time) + d):
			days += 1
	if days != 10:
		return "one day in seven: %d in 70" % days
	var m := Worship.call_minute(defs, "brackenford")
	var c := Worship.cfg(defs)
	if m < int(c.from_hour) * 60 or m > int(c.from_hour) * 60 + int(c.spread_minutes):
		return "the call goes out in the morning's window: minute %d" % m
	var dt := Worship.days_to(w, defs, "brackenford")
	if dt < 0 or dt > 6 or not Worship.is_day(w, defs, "brackenford", Clock.day(w.time) + dt):
		return "days to the next: %d" % dt
	return ""


func the_bubble_walks_to_the_shrine() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var ch := _shrine(w, home)
	if ch.is_empty():
		return "(no room for a temple at home)"
	var low := _shrine(w, home, "sower", "god_sticks")   # (a lesser shrine beside it: the best is the house)
	if low.is_empty() or Worship.house(w, defs, home)[0] != ch:
		return "the village's best shrine is its house of prayer: %s" % [Worship.house(w, defs, home)]
	var folk := [_who(w, "Hale"), _who(w, "Tamsin")]
	_pious(w, folk)
	_set_bent(w, home, {"pious": 0.4})
	for e in folk:
		e.ai["view"] = Bent._thousandths({"pious": 0.6, "hearth": 0.4})
	pc.pos = Places.area(w, home).get_center() + Vector2i(0, 2)
	_to_prayer_day(w, home)
	var r0 := Social.opinion(w, folk[0].id, folk[1].id)
	var came := false
	var walked := false
	for i in 12:
		Sim.run(w, defs, 600)
		for e in folk:
			if String(e.ai.get("goal", "")) == "worship":
				came = true
			if e.ai.has(Worship.CALL) and e.pos != null and Rect2i(int(ch.pos[0]), int(ch.pos[1]), 2, 2).grow(int(Worship.cfg(defs).reach)).has_point(e.pos):
				walked = true
	var ev := _events(w, "worshipped")
	if not came or not walked:
		return "called, Hale and Tamsin take it up (%s) and walk to the temple (%s)" % [came, walked]
	if ev.is_empty():
		return "they kept the day together: no worshipped event (%s, %s)" % [folk[0].ai.get(Worship.KEY), folk[1].ai.get(Worship.KEY)]
	var who: Array = ev[-1].who
	if not (who.has(folk[0].id) and who.has(folk[1].id)) or int(ev[-1].data.get("house", 0)) != 1:
		return "both, at the temple: %s" % [ev[-1]]
	if Worship.kept(w, defs, folk[0]) <= 0.5:
		return "a gathering at a temple counts: %.2f" % Worship.kept(w, defs, folk[0])
	if Social.opinion(w, folk[0].id, folk[1].id) <= r0:
		return "they think better of each other: %.1f -> %.1f" % [r0, Social.opinion(w, folk[0].id, folk[1].id)]
	print("  %s kept it: %.2f each; Hale of Tamsin %.1f -> %.1f" % [who.size(), Worship.kept(w, defs, folk[0]), r0, Social.opinion(w, folk[0].id, folk[1].id)])
	return _problems(w)


func away_they_keep_it_too() -> String:
	var w := _world()
	var folk := _folk(w, "eastmere", 3, ["devout", "steady"], "faith", "Mere")
	_pious(w, folk)
	_set_bent(w, "eastmere", {"pious": 0.45})
	Bent._rev += 1
	_to_prayer_day(w, "eastmere")
	Sim.run(w, defs, (int(Worship.cfg(defs).minutes) + 20) * 60)
	var kept := 0
	var tiers := {}
	for e in Places.members(w, "eastmere"):
		tiers[e.tier] = true
		if Worship.kept(w, defs, e) > 0.0:
			kept += 1
	if kept < 2:
		return "away from the player Eastmere's faithful keep it (tiers %s): %d" % [tiers.keys(), kept]
	print("  Eastmere (tiers %s): %d kept it" % [tiers.keys(), kept])
	return _problems(w)


func the_day_step_keeps_it() -> String:
	var w := _world()
	var folk := _folk(w, "brackenford", 4, ["devout", "steady"], "faith", "Dev")
	_pious(w, folk)
	Lazy.l("res://sim/systems/tier3.gd").lift_all(w, defs)
	w.skipping = true
	for d in 15:
		Chronicle.day(w, defs)
	w.skipping = false
	var ev := _events(w, "worshipped").filter(func(e): return String(e.data.get("place", "")) == "brackenford")
	if ev.size() < 2:
		return "two weeks skipped: Brackenford keeps its day twice: %d" % ev.size()
	var n := 0
	for e in folk:
		if Worship.quarters(e) >= 4:
			n += 1
	if n < 2:
		return "the devout kept it: %d" % n
	return ""


func belonging_without_friends() -> String:
	var w := _world()
	var e = _folk(w, "brackenford", 1, ["devout", "timid"], "", "Stranger")[0]
	var c: Dictionary = Worship._belonging_cfg(defs)
	var t0 := Needs.belonging_target(w, defs, e, c)
	e.ai[Worship.KEY] = {"d": Clock.day(w.time), "v": 85, "n": 4, "w": 0}
	var t1 := Needs.belonging_target(w, defs, e, c)
	var want := float(c.per_worship) * 0.85
	if absf((t1 - t0) - want) > 0.01 and t1 < 100.0:
		return "a newcomer with nobody close belongs %.1f more for the day of prayer kept (wanted %.1f): %.1f -> %.1f" % [t1 - t0, want, t0, t1]
	print("  a stranger's belonging %.1f -> %.1f" % [t0, t1])
	return ""


func it_fades() -> String:
	var w := _world()
	var e = _who(w, "Orrin")
	var c := Worship.cfg(defs)
	var d0 := Clock.day(w.time)
	e.ai[Worship.KEY] = {"d": d0, "v": 100, "n": 4, "w": 0}
	var at := []
	for d in [0, int(c.fresh_days), int(c.fresh_days) + int(c.fade_days) / 2 + 1, int(c.fresh_days) + int(c.fade_days) + 1]:
		var t := w.time
		w.time = (d0 + d) * Clock.DAY + 12 * Clock.HOUR
		at.append(Worship.kept(w, defs, e))
		w.time = t
	if at[0] < 0.99 or at[1] < 0.99 or at[2] <= 0.05 or at[2] >= 0.95 or at[3] > 0.0:
		return "full a week, half the week after, gone after that: %s" % [at]
	return ""


func the_player_prays_and_joins() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	pc.pos = Places.area(w, home).get_center()
	var ch := _shrine(w, home, "green", "god_shrine")
	if ch.is_empty():
		return "(no room for a shrine)"
	pc.pos = Places.beside(w, defs, ch, pc.pos)
	var no_god := Worship.pray_refusal(w, defs, pc)
	if not "follow no god" in no_god:
		return "following no god, no praying (and why): %s" % no_god
	Commands.apply(w, defs, {"type": "set_god", "god": "sower"})
	var theirs := Worship.pray_refusal(w, defs, pc)
	if not "This shrine is the Green's" in theirs:
		return "at another god's shrine, no praying (and why): %s" % theirs
	pc.pos = Places.area(w, home).position
	if not "a shrine of the Sower" in Worship.pray_refusal(w, defs, pc):
		return "away from any shrine (and why): %s" % Worship.pray_refusal(w, defs, pc)
	Commands.apply(w, defs, {"type": "set_god", "god": "green"})
	pc.pos = Places.beside(w, defs, ch, pc.pos)
	var why := Commands.apply(w, defs, {"type": "pray"})
	if why != "":
		return "at a shrine of their god the player prays: %s" % why
	var k := Worship.kept(w, defs, pc)
	if absf(k - float(Worship.cfg(defs).alone)) > 0.011:
		return "a prayer alone counts %.2f: %.2f" % [float(Worship.cfg(defs).alone), k]
	if Commands.apply(w, defs, {"type": "pray"}) == "":
		return "once a day"
	if _events(w, "prayed").is_empty() or String(_events(w, "prayed")[-1].data.get("g", "")) != "green":
		return "the prayer is written, with the god: %s" % [_events(w, "prayed")]
	# a gathering with the player in it
	var folk := [_who(w, "Hale"), _who(w, "Tamsin")]
	_pious(w, folk)
	_set_bent(w, home, {"pious": 0.4})
	for e in folk:
		e.ai["view"] = Bent._thousandths({"pious": 0.6, "hearth": 0.4})
	_to_prayer_day(w, home, 1)
	pc.action = null
	pc.pos = Places.beside(w, defs, ch, pc.pos)
	Sim.run(w, defs, (int(Worship.cfg(defs).minutes) + 5) * 60)
	var ev := _events(w, "worshipped")
	if ev.is_empty() or not ev[-1].who.has(pc.id):
		return "standing at the shrine when it ends, the player kept it with them: %s" % [ev]
	if Worship.kept(w, defs, pc) <= float(Worship.cfg(defs).alone):
		return "with others it counts for more: %.2f" % Worship.kept(w, defs, pc)
	var marks: Dictionary = pc.ai.get("trait_marks", {})
	if int(marks.get("devout", 0)) <= 0:
		return "the player leans devout for it: %s" % [marks]
	if Purpose.progress(w, defs, pc, {"id": "faith"}) <= 0.0:
		return "toward the aim to keep the faith"
	print("  the player prayed (%.2f), then kept it with %d others (%.2f); devout marks %d" % [float(Worship.cfg(defs).alone), ev[-1].who.size() - 1, Worship.kept(w, defs, pc), int(marks.devout)])
	return _problems(w)


## 0.87 (the chapel taken out): the faithful's building is a god's stick shrine, laid by a follower
## of the god most of them follow, and none once any shrine stands.
func a_village_of_faith_raises_a_shrine() -> String:
	var w := _world()
	_set_bent(w, "brackenford", {"pious": 0.45})
	var people := Bent._people(w, "brackenford")
	for e in people:
		if e.id != w.pc:
			Lazy.l("res://sim/systems/gods.gd").set_god(w, defs, e, "mender")
	var want := Bent.building_want(w, defs, "brackenford", people, {}, {})
	if String(want.get("type", "")) != "god_sticks":
		return "a village of faith wants a god's shrine: %s" % [want]
	var by = w.entities.get(int(want.get("by", -1)))
	if by == null or Lazy.l("res://sim/systems/gods.gd").of(by) != "mender":
		return "laid by one who follows the god most do: %s" % [want]
	if Priorities.plan(w, defs, by, "god_sticks") != "" or String(w.plans[-1].get("god", "")) != "mender":
		return "the plan is to their god: %s" % [w.plans[-1] if not w.plans.is_empty() else null]
	if not Bent.building_want(w, defs, "brackenford", people, {}, {}).is_empty():
		return "one shrine planned is enough: %s" % [Bent.building_want(w, defs, "brackenford", people, {}, {})]
	w.plans.pop_back()
	if not Bent.building_want(w, defs, "brackenford", people, {}, {"god_temple": true}).is_empty():
		return "none with a shrine of any kind standing"
	_set_bent(w, "brackenford", {})
	want = Bent.building_want(w, defs, "brackenford", people, {}, {})
	if String(want.get("type", "")) == "god_sticks":
		return "an even village doesn't"
	return ""


func the_aim_to_keep_the_faith() -> String:
	var w := _world()
	var e = _folk(w, "brackenford", 1, ["devout", "steady"], "faith")[0]
	var c := Worship.cfg(defs)
	for i in 5:
		Worship._credit(w, defs, e, 1.0, int(c.per_gathering))
	var p := Purpose.progress(w, defs, e, e.ai.aim)
	var want := 5.0 / float(defs.get_def("goals", "faith").count)
	if absf(p - want) > 0.001:
		return "five days kept: %.3f of the aim (wanted %.3f)" % [p, want]
	var devout_mult: float = Lazy.l("res://sim/systems/traits.gd").goal_mult(defs, e, "faith")
	var bold = _folk(w, "brackenford", 1, ["bold", "ambitious"])[0]
	if devout_mult <= Lazy.l("res://sim/systems/traits.gd").goal_mult(defs, bold, "faith"):
		return "the devout are drawn to it most"
	return ""


func it_holds_them_at_home() -> String:
	var w := _world()
	var e = _who(w, "Orrin")
	var home := Places.home_id(w, e)
	Bent.day(w, defs)
	var t0 := Bent.moving_term(w, defs, e, home)
	e.ai[Bent.FIT] = -60
	var m0 := Bent.misfit(w, defs, e)
	e.ai[Worship.KEY] = {"d": Clock.day(w.time), "v": 100, "n": 4, "w": 0}
	var t1 := Bent.moving_term(w, defs, e, home)
	var m1 := Bent.misfit(w, defs, e)
	var c := Worship.cfg(defs)
	if absf((t1 - t0) - float(c.tie)) > 0.001:
		return "home holds them %.2f more: %.3f" % [float(c.tie), t1 - t0]
	if m0 <= 0.0 or absf(m1 - m0 * (1.0 - float(c.hold))) > 0.0001:
		return "the wish to leave x %.2f: %.4f -> %.4f" % [1.0 - float(c.hold), m0, m1]
	return ""


func word_of_it_gets_about() -> String:
	var w := _world()
	var folk := _folk(w, "brackenford", 3, ["devout", "steady"], "faith", "Dev")
	Worship.keep(w, defs, "brackenford", folk, 1.0, true)
	var ev: Dictionary = _events(w, "worshipped")[-1]
	if not Repute.from_event(w, defs, ev):
		return "the gathering is a deed"
	var n := 0
	for e in folk:
		if e.ai.get("deeds", {}).has("devout"):
			n += 1
	if n != 3:
		return "each of those who kept it: %d of 3" % n
	return ""


func no_draws_and_nothing_at_night() -> String:
	var w := _world()
	var folk := _folk(w, "brackenford", 3, ["devout", "steady"], "faith", "Dev")
	_pious(w, folk)
	_to_prayer_day(w, "brackenford", 3)
	var st: int = w.rng.state
	var t := w.time
	for i in int(Worship.cfg(defs).minutes) + 10:
		Worship.minute(w, defs)
		w.time += 60
	if w.rng.state != st:
		return "the day of prayer draws nothing from world.rng"
	if _events(w, "worshipped").is_empty():
		return "(it was kept)"
	var n := _events(w, "worshipped").size()
	w.time = Clock.day(w.time) * Clock.DAY + Clock.DAY   # midnight of the next
	for i in 6 * 60:
		Worship.minute(w, defs)
		w.time += 60
	if _events(w, "worshipped").size() != n:
		return "nothing at night"
	return ""


func the_woods_live_on_less() -> String:
	var w := _world()
	_set_bent(w, "eastmere", {"hunting": 0.45})
	var e = Bent._people(w, "eastmere")[0]
	Bent._frugal_sync(w, defs, e, "eastmere")
	var v := Bent.effect(w, defs, "eastmere", "frugal")
	if v <= 0.0:
		return "a village of the woods is frugal: %.3f" % v
	var food := 1.0
	var warm := 1.0
	for m in e.modifiers:
		if String(m.get("source", "")) == Bent.FRUGAL:
			if String(m.need) == "food":
				food = float(m.rate_mult)
			elif String(m.need) == "warmth":
				warm = float(m.rate_mult)
	if absf(food - (1.0 - v)) > 0.001 or absf(warm - (1.0 - v)) > 0.001:
		return "food and warmth run down %.3f slower: %.3f, %.3f" % [v, food, warm]
	var other = _folk(w, "eastmere", 1, ["steady", "caring"], "", "Plain")[0]
	other.modifiers = []
	other.needs["food"] = 100.0
	e.needs["food"] = 100.0
	Needs.tick(w, defs, e, 10 * 3600)
	Needs.tick(w, defs, other, 10 * 3600)
	var used_e := 100.0 - float(e.needs.food)
	var used_o := 100.0 - float(other.needs.food)
	if absf(used_e - used_o * (1.0 - v)) > 0.05 * used_o:
		return "ten hours: %.2f against %.2f of food (wanted x%.3f)" % [used_e, used_o, 1.0 - v]
	_set_bent(w, "eastmere", {})
	Bent._frugal_sync(w, defs, e, "eastmere")
	for m in e.modifiers:
		if String(m.get("source", "")) == Bent.FRUGAL:
			return "an even village lives as anyone does: the modifier goes"
	print("  the woods at strength %.2f: food and warmth x%.3f; ten hours' food %.2f against %.2f" % [Bent.strength(w, defs, "eastmere", "hunting"), 1.0 - v, used_e, used_o])
	return ""


func stone_and_iron_make_finer_gear() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var home := Places.home_id(w, orrin)
	_set_bent(w, home, {})
	if Bent.craft(w, defs, orrin, "craft_levels", "smithing") > 0.0:
		return "an even village works as anyone does"
	_set_bent(w, home, {"mining": 0.45})
	var st := Bent.strength(w, defs, home, "mining")
	var lv := Bent.craft(w, defs, orrin, "craft_levels", "smithing")
	var want := st * float(Bent.theme(defs, "mining").effects.craft_levels)
	if absf(lv - want) > 0.001:
		return "smiths of stone and iron work %.2f levels better: %.2f" % [want, lv]
	if Bent.craft(w, defs, orrin, "craft_levels", "cooking") > 0.0:
		return "only at its own crafts"
	var proc := ""
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("skill", "")) == "smithing" and String(d.get("kind", "")) == "craft":
			proc = pid
			break
	var pace: float = Lazy.l("res://sim/systems/work.gd").workshop_pace(w, defs, orrin, defs.get_def("processes", proc))
	var want_p := 1.0 + st * float(Bent.theme(defs, "mining").effects.craft_pace)
	if absf(pace - want_p) > 0.001:
		return "%s goes x%.2f faster: x%.2f" % [proc, want_p, pace]
	var Quality = Lazy.l("res://sim/systems/quality.gd")
	var sk := float(orrin.skills.get("smithing", 0.0))
	print("  stone and iron at %.2f: smiths as %.1f levels better (good work %.0f%% -> %.0f%%), %s x%.2f faster" % [st, lv,
			100.0 * Quality.chance_good(sk), 100.0 * Quality.chance_good(sk + lv), proc, pace])
	return ""


func it_saves_and_loads() -> String:
	var w := _world()
	var folk := _folk(w, "brackenford", 3, ["devout", "steady"], "faith", "Dev")
	Worship.keep(w, defs, "brackenford", folk, 1.0, true)
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	if back.world == null:
		return "reload: %s" % back.error
	var w2: World = back.world
	for e in folk:
		if str(e.ai.get(Worship.KEY)) != str(w2.entities[e.id].ai.get(Worship.KEY)):
			return "%s's keeping comes back: %s vs %s" % [e.name, e.ai.get(Worship.KEY), w2.entities[e.id].ai.get(Worship.KEY)]
	if str(_pe(w, "brackenford").ai.get(Worship.LAST)) != str(_pe(w2, "brackenford").ai.get(Worship.LAST)):
		return "the place's last day of prayer comes back"
	return _problems(w2)


func old_worlds_load() -> String:
	if fixtures == "":
		return "run with -- --fixtures /abs/fixtures/saves"
	var n := 0
	for f in DirAccess.get_files_at(fixtures):
		if not f.ends_with(".json"):
			continue
		var r := Store.read_world_file(fixtures.path_join(f), defs)
		if r.world == null:
			return "%s: %s" % [f, r.error]
		var w: World = r.world
		w._defs = defs
		Bent.day(w, defs)
		for p in w.map.places:
			if not Bent._people(w, String(p.id)).is_empty() and not Bent.shares(w, String(p.id)).has("pious"):
				if Bent.shares(w, String(p.id)).is_empty():
					return "%s: %s should have a bent after its first day" % [f, p.id]
		var pr := Invariants.check(w, defs)
		if not pr.is_empty():
			return "%s: %s" % [f, pr]
		n += 1
	print("  %d old worlds load and turn" % n)
	return ""


## 1.3 (prayer_call; playtest: "I've never heard any kind of call to prayer"): the call goes out to the
## player of that village, once a day of prayer, awake; never asleep, and never to another village's.
func the_player_hears_the_call() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if _shrine(w, home).is_empty():
		return "(no room for a temple at home)"
	var folk := [_who(w, "Hale"), _who(w, "Tamsin")]
	_pious(w, folk)
	_set_bent(w, home, {"pious": 0.4})
	for e in folk:
		e.ai["view"] = Bent._thousandths({"pious": 0.6, "hearth": 0.4})
	pc.pos = Places.area(w, home).get_center() + Vector2i(0, 2)
	_to_prayer_day(w, home)
	var n0 := _events(w, "prayer_called").size()
	for i in 12:
		Sim.run(w, defs, 600)
	var heard := _events(w, "prayer_called")
	if heard.size() != n0 + 1:
		return "the call is heard once on the day: %d" % (heard.size() - n0)
	var ev: Dictionary = heard[-1]
	if not ev.who.has(pc.id) or String(ev.data.get("place", "")) != home or int(ev.data.get("until", 0)) <= int(ev.t):
		return "the call names the player, home, and when it ends: %s" % [ev]
	var said: String = EventText.told(ev, w, defs)
	if said == "" or not said.contains("call to prayer"):
		return "the call has its sentence: %s" % said
	var where: String = Worship.where_words(w, defs, home)
	if not where.begins_with("at "):
		return "where they gather: %s" % where
	# Asleep on the next day of prayer: no call heard.
	_to_prayer_day(w, home)
	var n1 := _events(w, "prayer_called").size()
	Commands.apply(w, defs, {"type": "sleep"})
	for i in 12:
		Sim.run(w, defs, 600)
	if pc.action != null and String(pc.action.type) == "sleep" and _events(w, "prayer_called").size() != n1:
		return "asleep, the call isn't heard"
	print("  heard: %s (%s)" % [said, where])
	return _problems(w)
