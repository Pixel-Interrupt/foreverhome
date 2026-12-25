extends SceneTree
## Raid timing and the watch, and flags on the map (0.67 "Bands": sim/systems/strike.gd, flags.gd).
## A refused band strikes when its leader's nature says: a bold one by day within a few hours, a
## cautious one at night, anyone else by day after longer; always in the day's light (put off to the
## next morning when late). The warning is "The village will post a watch"; while the band is
## expected villagers keep near home, armed, guards by the stores by day too; after, back to work.
## A band beaten before it strikes doesn't come; a band told of (off the player's eyes) is a clash
## by day or night by the same rule; a skip settles it at once; a band refused before the rule
## comes at night; a save while one is expected goes on exactly. Flags: placed, refused, kept in
## the save, taken away; an older world has none. Again on the player's world when given.
##   godot --headless --path game --script res://tools/check_watch067.gd -- [--playtest /abs/world15.json] [--only name]
## tests/test_watch067.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Strike := preload("res://sim/systems/strike.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Raids := preload("res://sim/systems/raids.gd")
const AI := preload("res://sim/systems/ai.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const BOLD := ["bold", "curious"]
const CAUTIOUS := ["timid", "curious"]
const PLAIN := ["steady", "curious"]

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["a_bold_leader_strikes_by_day_within_hours", "a_cautious_leader_strikes_at_night", "a_plain_leader_waits_longer_by_day",
			"the_strike_keeps_to_the_light", "the_warning_says_a_watch", "villagers_stay_home_armed_while_expected",
			"and_go_back_to_work_after", "a_band_beaten_first_still_doesnt_come", "an_off_screen_clash_by_day_or_night",
			"a_skip_settles_it_at_once", "a_band_refused_before_comes_at_night", "a_save_while_expected_goes_on_exactly",
			"flags_placed_kept_and_taken_away", "on_the_playtest_world"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _keep_well(people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0
		e.hp = e.hp_max


func _run(w: World, hours: int, until := Callable(), also := []) -> bool:
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well([w.pc_entity()] + also)
		if until.is_valid() and until.call():
			return true
	return false


## The invariants' complaints, less any the world came with (`known`: an older world's own).
func _problems(w: World, known := []) -> String:
	var p := []
	for x in Invariants.check(w, defs):
		p.append(x)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	p = p.filter(func(x): return not known.has(x))
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


func _band(w: World, place := "homestead") -> Dictionary:
	for on in Story.state(w, place).get("on", []):
		if on.has("g") or on.has("told"):
			return on
	return {}


func _light(t: int) -> float:
	return Clock.daylight(t, defs.config.calendar)


## The homestead made worth a band, a band of `n` camped, its demand come (the next morning).
func _greedy(w: World, n := 3) -> String:
	var st = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(st.storage, "coin", 300)
	w.ledger_change("coin", 300)
	Inventory.add(st.storage, "dried_meat", 90)
	w.ledger_change("dried_meat", 90)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, "homestead", "greedy", {"n": n}):
		return "the greedy band should have come"
	if _run(w, 40, func():
		var pp = w.pc_entity().ai.get("petition")
		if pp is Dictionary and String(pp.get("kind", "")) == "settle":
			w.pc_entity().ai.erase("petition")   # (0.99: a settler's asking may come first: set aside, it isn't what this is about)
			return false
		return pp != null):
		return ""
	return "the band's demand should come"


## A band whose leader has `traits`, its demand refused by the player: [on, the time] or [why].
func _refused(w: World, traits: Array, n := 3) -> Array:
	var msg := _greedy(w, n)
	if msg != "":
		return [msg]
	var on := _band(w)
	var lead = w.entities.get(int(on.get("lead", -1)))
	if lead == null:
		return ["the band should have a leader"]
	lead.ai["traits"] = traits.duplicate()
	var t := w.time
	var said := _go(w, {"type": "petition", "choice": "refuse"})
	if said != "":
		return ["refusing should work: %s (%s)" % [said, w.pc_entity().ai.get("petition")]]
	if String(on.get("stage", "")) != "raid" or not on.has("strike"):
		return ["refused, the band should plan its strike (%s)" % [on]]
	return [on, t]


## Hours on until the band sets out (raid_set_out, bold): its time, or -1.
func _set_out_at(w: World, since: int, hours := 30) -> int:
	var at := [-1]   # (a lambda takes a copy of a plain local: the box is shared)
	_run(w, hours, func():
		var evs := _events(w, "raid_set_out", since).filter(func(ev): return bool(ev.data.get("bold", false)))
		if not evs.is_empty():
			at[0] = int(evs[0].t)
			return true
		return false)
	return at[0]


## A village out of the player's eyes with people and a store (its band is only told of).
func _away_place(w: World) -> String:
	Sim.run(w, defs, 5 * 60)   # (the tiers worked out once)
	for p in w.map.places:
		var pid := String(p.id)
		if pid == "homestead" or Places.is_group_home(pid) or Story.seen(w, pid) or Places.members(w, pid).size() < 2:
			continue
		if not Places.stores(w, defs, Places.area(w, pid)).is_empty():
			return pid
	return ""


func _members(w: World, place := "homestead") -> Array:
	return Places.members(w, place).filter(func(m): return m.id != w.pc and m.alive)


func _armed(e) -> bool:
	for sk in e.inventory:
		if defs.get_def("items", String(sk.item)).has("weapon"):
			return true
	return false


func _disarm(w: World, e) -> void:
	for sk in e.inventory.duplicate():
		if defs.get_def("items", String(sk.item)).has("weapon"):
			w.ledger_change(String(sk.item), -int(sk.qty))
			e.inventory.erase(sk)


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)   # (through the save's own text)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


# --- when ---------------------------------------------------------------------------------------

func a_bold_leader_strikes_by_day_within_hours() -> String:
	var w := _world()
	var r := _refused(w, BOLD)
	if r.size() == 1:
		return r[0]
	var on: Dictionary = r[0]
	var t0: int = r[1]
	if Strike.temper(w, defs, on) != "bold" or Strike.by(on) != "day":
		return "a bold leader strikes by day (%s, %s)" % [Strike.temper(w, defs, on), Strike.by(on)]
	if int(on.strike) - t0 > 3 * Clock.HOUR or int(on.strike) <= t0:
		return "within a few hours: planned %.1f h after the refusal" % [float(int(on.strike) - t0) / Clock.HOUR]
	var at := _set_out_at(w, t0)
	if at < 0:
		return "the band should set out"
	print("  (refused at %02d:%02d, set out at %02d:%02d)" % [Clock.hour(t0), Clock.minute(t0), Clock.hour(at), Clock.minute(at)])
	if at - t0 > 3 * Clock.HOUR + Clock.HOUR or _light(at) <= 0.0:
		return "set out by day within a few hours (%.1f h after, light %.2f)" % [float(at - t0) / Clock.HOUR, _light(at)]
	return _problems(w)


func a_cautious_leader_strikes_at_night() -> String:
	var w := _world()
	var r := _refused(w, CAUTIOUS)
	if r.size() == 1:
		return r[0]
	var on: Dictionary = r[0]
	if Strike.by(on) != "night":
		return "a cautious leader strikes by night (%s)" % Strike.by(on)
	var at := _set_out_at(w, int(r[1]))
	if at < 0:
		return "the band should set out"
	print("  (set out at %02d:00)" % Clock.hour(at))
	if not Clock.hour(at) in Raids.SET_OUT_HOURS or _light(at) > 0.0:
		return "at night, not %02d:00" % Clock.hour(at)
	return _problems(w)


func a_plain_leader_waits_longer_by_day() -> String:
	var w := _world()
	var r := _refused(w, PLAIN)
	if r.size() == 1:
		return r[0]
	var on: Dictionary = r[0]
	var t0: int = r[1]
	if Strike.temper(w, defs, on) != "plain" or Strike.by(on) != "day":
		return "a plain leader strikes by day (%s, %s)" % [Strike.temper(w, defs, on), Strike.by(on)]
	if int(on.strike) - t0 < 2 * Clock.HOUR:
		return "a plain leader waits longer than a bold one (%.1f h)" % [float(int(on.strike) - t0) / Clock.HOUR]
	var at := _set_out_at(w, t0)
	if at < 0:
		return "the band should set out"
	print("  (refused at %02d:00, set out at %02d:00 on day %d)" % [Clock.hour(t0), Clock.hour(at), Clock.day(at) - Clock.day(t0)])
	if _light(at) <= 0.0:
		return "by day, not %02d:00" % Clock.hour(at)
	return _problems(w)


## Any refusal hour, any season, each nature: a day strike falls in its day's fighting light, a
## night one at the set-out hours; late in the day it waits for the morning; the same world and
## the same refusal give the same strike (world.rng, nothing else).
func the_strike_keeps_to_the_light() -> String:
	var w := _world()
	var cal: Dictionary = defs.config.calendar
	var base: int = Clock.day(w.time) * Clock.DAY
	var morning := 0
	for season in 4:
		for hour in 24:
			for tr in [BOLD, PLAIN, CAUTIOUS]:
				w.time = base + season * int(cal.season_days) * Clock.DAY + hour * Clock.HOUR + 20 * 60
				var on := {"id": 1, "place": "homestead", "nature": tr}
				Strike.plan(w, defs, on)
				var s := int(on.strike)
				if s <= w.time:
					return "a strike lies ahead (%s at %02d:20: %d)" % [tr, hour, s - w.time]
				if String(on.by) == "night":
					if not Clock.hour(s) in Raids.SET_OUT_HOURS or _light(s) > 0.0 or s - w.time > Clock.DAY:
						return "a night strike at the night's set-out hours, that night (%02d:00)" % Clock.hour(s)
					continue
				var win := Strike.window(cal, s)
				if Clock.hour(s) < int(win[0]) or Clock.hour(s) > int(win[1]) or _light(s) <= 0.0:
					return "a day strike in the day's light (%s, refused %02d:20 in %s: %02d:00, window %s)" % [tr, hour, Clock.season(w.time, cal), Clock.hour(s), win]
				if Clock.day(s) > Clock.day(w.time):
					morning += 1
					if Clock.hour(s) > int(win[0]) + int(Strike.MORNING_SLACK[1]):
						return "put off, it comes early in the morning (%02d:00)" % Clock.hour(s)
				elif s - w.time > (int(Strike.LATER_HOURS[1]) + 1) * Clock.HOUR and hour >= int(win[0]):
					return "the same day, within the wait (%.1f h)" % [float(s - w.time) / Clock.HOUR]
	if morning == 0:
		return "a late refusal should be put off to the morning"
	# the same world, the same refusal: the same strike
	var a := _world(11)
	var b := _world(11)
	var oa := {"id": 3, "place": "homestead", "nature": PLAIN}
	var ob := {"id": 3, "place": "homestead", "nature": PLAIN}
	Strike.plan(a, defs, oa)
	Strike.plan(b, defs, ob)
	if int(oa.strike) != int(ob.strike) or a.rng.state != b.rng.state:
		return "seeded runs keep the same strike"
	# a told band's leader has a nature of its own, the same each time
	var t1 := {"id": 5, "place": "brackenford"}
	var t2 := {"id": 5, "place": "brackenford"}
	if Strike.nature(w, defs, t1) != Strike.nature(w, defs, t2) or Strike.nature(w, defs, t1).size() != 2:
		return "a told band's nature from its place and number (%s, %s)" % [Strike.nature(w, defs, t1), Strike.nature(w, defs, t2)]
	print("  (%d of the day strikes put off to the morning)" % morning)
	return ""


func the_warning_says_a_watch() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	var p := Petitions.pending(w)
	for o in Petitions.options(w, defs, p):
		if String(o.id) == "refuse" and (not String(o.sub).contains("The village will post a watch") or String(o.sub).contains("night")):
			return "the refusal's warning: %s" % o.sub
	for kind in ["revenge", "pursuers"]:
		for o in Petitions.options(w, defs, {"kind": kind, "n": 3, "want": 10, "place": "homestead", "fid": -1}):
			if String(o.id) == "refuse" and (not String(o.sub).contains("The village will post a watch") or String(o.sub).contains("night")):
				return "%s: %s" % [kind, o.sub]
	_go(w, {"type": "petition", "choice": "refuse"})
	for ev in _events(w, "demand_refused"):
		var t := EventText.sentence(ev, w, defs)
		if not t.contains("the village will post a watch") or t.contains("night"):
			return "the refusal's words: %s" % t
	var help := Help.text("trouble", defs)
	if help.contains("come for the stores in the night") or not help.contains("posts a watch"):
		return "Help says how it is now"
	for ev in [{"t": 12 * Clock.HOUR, "kind": "raid_set_out", "who": [w.pc], "data": {"bold": true, "target": "homestead"}},
			{"t": 0, "kind": "sally_over", "who": [w.pc], "data": {"place": "homestead", "nm": "the band", "outcome": "beaten", "dead": 2}}]:
		var t := EventText.sentence(ev, w, defs)
		if t.contains("night") or t.contains("tonight"):
			return "by day, no night in it: %s" % t
	return _problems(w)


func villagers_stay_home_armed_while_expected() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	var on := _band(w)
	w.entities[int(on.lead)].ai["traits"] = PLAIN.duplicate()
	var ms := _members(w).filter(func(m): return Threat.fighter(w, defs, m) > 0.0)
	if ms.size() < 2:
		return "the homestead needs two grown villagers (%d)" % ms.size()
	var home := AI.home_area(w, defs, ms[0])
	# one out in the woods, one with no weapon (a spear in the store at home)
	var out: Vector2i = Places.free_beside(w, Rect2i(home.position - Vector2i(12, 0), Vector2i.ONE), home.position - Vector2i(12, 0))
	ms[0].pos = out
	ms[0].tier = 1
	ms[0].action = null
	ms[0].ai["next_think"] = 0
	_disarm(w, ms[1])
	var st = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(st.storage, "spear", 1)
	w.ledger_change("spear", 1)
	if not AI.keeps_in(w, defs, ms[0], {"name": "gather_food"}) == AI.woods_unsafe(w, defs):
		return "before the refusal nothing keeps them in by day"
	var t0 := w.time
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return "refusing should work"
	if not Strike.expected(w, "homestead") or not Strike.expected_for(w, ms[0]):
		return "refused, the band is expected"
	if not AI.keeps_in(w, defs, ms[0], {"name": "gather_food"}):
		return "an errand out keeps them in while it's expected"
	var guards := false
	var outside := []
	for minute in 150:
		Sim.run(w, defs, 60)
		_keep_well([w.pc_entity()] + ms)
		if String(on.get("stage", "")) != "raid":
			break
		for m in ms:
			if Trouble.on_watch(w, m):
				guards = guards or _light(w.time) > 0.0
		if minute >= 45:
			for m in ms:
				if m.tier == 1 and m.pos != null and not home.has_point(m.pos) and m.combat.is_empty() and not m.ai.has("raid") and not m.ai.has("follow"):
					outside.append("%s at %s (%s)" % [m.name, m.pos, m.ai.get("goal", "")])
	print("  (refused at %02d:00; strike planned %02d:00; at %02d:00 %s at %s)" % [Clock.hour(t0), Clock.hour(int(on.strike)), Clock.hour(w.time), ms[0].name, ms[0].pos])
	if String(on.get("stage", "")) != "raid":
		return "the band shouldn't have struck yet for this (stage %s)" % on.stage
	if not outside.is_empty():
		return "villagers stay near home while it's expected: %s" % [outside.slice(0, 4)]
	if not guards:
		return "a watch is posted by day: guards by the stores"
	if _events(w, "watch_kept", t0).is_empty():
		return "the watch is said"
	if not _armed(ms[1]) or Inventory.count(ms[1].inventory, "spear") == 0:
		return "the unarmed takes up the spear the store holds (%s carries %s)" % [ms[1].name, ms[1].inventory.map(func(s): return s.item)]
	return _problems(w)


func and_go_back_to_work_after() -> String:
	var w := _world()
	var r := _refused(w, PLAIN)
	if r.size() == 1:
		return r[0]
	var on: Dictionary = r[0]
	_run(w, 1)
	var ms := _members(w)
	if not ms.any(func(m): return Trouble.on_watch(w, m)):
		return "a guard by day while it's expected"
	# the band falls (as if beaten off): it's over
	for e in Story._alive_members(w, on):
		Combat.leave_combat(w, e)
		Needs.die(w, defs, e, "wounds")
	_run(w, 1, Callable(), ms)
	if Strike.expected(w, "homestead"):
		return "with the band gone nothing is expected"
	if AI.keeps_in(w, defs, ms[0], {"name": "gather_food"}) and not AI.woods_unsafe(w, defs):
		return "after, nothing keeps them in by day"
	_run(w, Strike.WATCH_HOURS + 1, Callable(), ms)
	if _light(w.time) > 0.0:
		for m in ms:
			if m.ai.has("watch"):
				return "after, the day's guards stand down (%s until %02d:00)" % [m.name, Clock.hour(int(m.ai.watch))]
	return _problems(w)


## A band beaten (half dead) by day before it strikes gives up its raid: 0.66's rule, with a bold
## leader who would come within hours.
func a_band_beaten_first_still_doesnt_come() -> String:
	var w := _world()
	var r := _refused(w, BOLD, 4)
	if r.size() == 1:
		return r[0]
	var on: Dictionary = r[0]
	var band: Array = Story._alive_members(w, on)
	if band.size() < 4:
		return "a band of four for this (%d)" % band.size()
	band = band.filter(func(e): return e.id != int(on.lead))
	for i in 2:
		Combat.leave_combat(w, band[i])
		Needs.die(w, defs, band[i], "wounds")
	on["fought"] = 1
	var at := _set_out_at(w, int(r[1]), 30)
	if at >= 0:
		return "a band beaten before it strikes shouldn't come (set out %02d:00)" % Clock.hour(at)
	var row := Story._log_entry(w, "homestead", int(on.id))
	if not String(row.get("o", "")).contains("beaten"):
		return "the story's log should say beaten (%s)" % row.get("o", "")
	return _problems(w)


## Brackenford, far from the player: a band only told of. Refused, it strikes by day (bold) or by
## night (cautious) as a clash by the numbers.
func an_off_screen_clash_by_day_or_night() -> String:
	for tr in [BOLD, CAUTIOUS]:
		var w := _world()
		var away := _away_place(w)
		if away == "":
			return "a village out of the player's eyes"
		var st = Places.stores(w, defs, Places.area(w, away))[0]
		Inventory.add(st.storage, "coin", 200)
		w.ledger_change("coin", 200)
		Prosperity._memo = {}
		if not Story._fire_greedy(w, defs, away, "greedy", {"n": 3}):
			return "a band should come to the village"
		var on := _band(w, away)
		if not bool(on.get("told", false)):
			return "off the player's eyes, a told band"
		on["nature"] = tr.duplicate()
		var s := Story.state(w, away)
		var p := {}
		for it in s.next.duplicate():
			if String(it.do) == "petition" and int(it.p.get("on", -1)) == int(on.id):
				p = it.p
				s.next.erase(it)
		if p.is_empty():
			return "the band's demand should be on its way"
		var t0 := w.time
		Story.answered(w, defs, p, "refuse")
		on["refused_by"] = -1   # (nobody to lead them out: the strike itself is what's looked at)
		if Strike.by(on) != ("day" if tr == BOLD else "night"):
			return "%s: by %s" % [tr, Strike.by(on)]
		var box := [-1]
		_run(w, 30, func():
			var cs := _events(w, "clash", t0).filter(func(ev): return String(ev.data.get("place", "")) == away)
			if not cs.is_empty():
				box[0] = int(cs[0].t)
				return true
			return false)
		var at: int = box[0]
		if at < 0:
			return "%s: the clash should come" % [tr]
		print("  (%s: the clash at %02d:00, %.1f h after the refusal)" % [tr[0], Clock.hour(at), float(at - t0) / Clock.HOUR])
		if tr == BOLD and (_light(at) <= 0.0 or at - t0 > 4 * Clock.HOUR):
			return "a bold band's clash by day within hours (%02d:00)" % Clock.hour(at)
		if tr == CAUTIOUS and _light(at) > 0.0:
			return "a cautious band's clash at night (%02d:00)" % Clock.hour(at)
		if not _band(w, away).is_empty():
			return "after its raid the told band goes"
		var msg := _problems(w)
		if msg != "":
			return msg
	return ""


func a_skip_settles_it_at_once() -> String:
	var w := _world()
	var away := _away_place(w)
	if away == "":
		return "a village out of the player's eyes"
	var st = Places.stores(w, defs, Places.area(w, away))[0]
	Inventory.add(st.storage, "coin", 200)
	w.ledger_change("coin", 200)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, away, "greedy", {"n": 3}):
		return "a band should come to the village"
	var on := _band(w, away)
	on["nature"] = PLAIN.duplicate()
	var s := Story.state(w, away)
	for it in s.next.duplicate():
		if String(it.do) == "petition" and int(it.p.get("on", -1)) == int(on.id):
			s.next.erase(it)
			Story.answered(w, defs, it.p, "refuse")
	if not on.has("strike"):
		return "refused live, the strike is planned"
	var n := w.events.size()
	Skip.begin(w, defs)
	Skip.run(w, defs, 2)
	Skip.finish(w, defs, 1)
	if not _band(w, away).is_empty():
		return "the skip settles the band (stage %s)" % _band(w, away).stage
	var settled := false
	for i in range(n, w.events.size()):
		if String(w.events[i].kind) in ["clash", "sally_over"] and String(w.events[i].data.get("place", "")) == away:
			settled = true
	if not settled:
		return "the skip's day settles it by the numbers"
	# a refusal in the day step plans nothing (the raid comes at once)
	var on2 := {"id": 9, "place": away, "nature": BOLD}
	w.skipping = true
	Strike.plan(w, defs, on2)
	w.skipping = false
	if on2.has("strike"):
		return "no strike planned in a skip"
	return _problems(w)


## A band refused before this rule (no `strike` on it) comes at night, as it was told.
func a_band_refused_before_comes_at_night() -> String:
	var w := _world()
	var r := _refused(w, BOLD)
	if r.size() == 1:
		return r[0]
	var on: Dictionary = r[0]
	on.erase("strike")
	on.erase("by")
	if Strike.by(on) != "night":
		return "an old refusal reads as night"
	var at := _set_out_at(w, int(r[1]))
	if at < 0:
		return "it should still come"
	if not Clock.hour(at) in Raids.SET_OUT_HOURS or _light(at) > 0.0:
		return "at night, as it was told (%02d:00)" % Clock.hour(at)
	return _problems(w)


func a_save_while_expected_goes_on_exactly() -> String:
	var w := _world()
	var r := _refused(w, PLAIN)
	if r.size() == 1:
		return r[0]
	_run(w, 1)
	Flags.place(w, 10, 12, "Left raft here")
	var w2 := _reload(w)
	if w2 == null:
		return "the save should load"
	if _json(w) != _json(w2):
		return "the save should round-trip exactly while a band is expected"
	var on2 := _band(w2)
	if int(on2.get("strike", -1)) != int(r[0].strike) or not Strike.expected(w2, "homestead"):
		return "the strike and the watch are in the save"
	_run(w, 12)
	_run(w2, 12)
	if _json(w) != _json(w2):
		return "the loaded world should go on exactly as the one that wasn't saved (through the strike)"
	return _problems(w2)


# --- flags ---------------------------------------------------------------------------------------

func flags_placed_kept_and_taken_away() -> String:
	var w := _world()
	if not Flags.all(w).is_empty():
		return "a new world has no flags"
	if _go(w, {"type": "flag", "x": 40, "y": 50, "note": "   "}) == "":
		return "a flag wants a few words"
	if _go(w, {"type": "flag", "x": -3, "y": 50, "note": "Here"}) == "":
		return "off the map is refused"
	if _go(w, {"type": "flag", "x": 40, "y": 50, "note": "Left  raft\nhere, by the long bend in the river past the ford"}) != "":
		return "a flag should go down"
	var f: Dictionary = Flags.all(w)[0]
	if String(f.note) != "Left raft here, by the long bend in the ri".substr(0, Flags.NOTE_MOST).strip_edges() or int(f.x) != 40 or int(f.y) != 50:
		return "one line, trimmed to %d letters: '%s'" % [Flags.NOTE_MOST, f.note]
	_go(w, {"type": "flag", "x": 41, "y": 52, "note": "Berries"})
	var bree = _members(w, "brackenford")[0] if not _members(w, "brackenford").is_empty() else null
	if bree != null and _go(w, {"type": "flag", "x": 1, "y": 1, "note": "Mine", "who": bree.id}) == "":
		return "flags are the player's own"
	var w2 := _reload(w)
	if w2 == null or str(Flags.all(w2)) != str(Flags.all(w)) or _json(w) != _json(w2):
		return "flags kept with the world (%s)" % [Flags.all(w2) if w2 != null else null]
	if _go(w2, {"type": "unflag", "id": int(f.id)}) != "" or Flags.all(w2).size() != 1 or String(Flags.all(w2)[0].note) != "Berries":
		return "taken away, the other stays"
	if _go(w2, {"type": "unflag", "id": int(f.id)}) == "":
		return "no such flag twice"
	_go(w2, {"type": "unflag", "id": int(Flags.all(w2)[0].id)})
	if w2.entities[w2.homestead].ai.has("flags"):
		return "the last taken, nothing is left in the save"
	for i in Flags.MOST:
		Flags.place(w2, i, 3, "f%d" % i)
	if _go(w2, {"type": "flag", "x": 2, "y": 9, "note": "one more"}) == "":
		return "at most %d" % Flags.MOST
	var ids := {}
	for x in Flags.all(w2):
		ids[int(x.id)] = true
	if ids.size() != Flags.MOST:
		return "each flag its own id"
	return _problems(w2)


# --- the player's world ----------------------------------------------------------------------------

func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "can't read " + playtest
	var w: World = r.world
	w._defs = defs
	w.checks = true
	var known := Array(Invariants.check(w, defs))
	if not known.is_empty():
		print("  (the world comes with %d complaints of its own: %s)" % [known.size(), known.slice(0, 2)])
	var evs0 := w.events.size()
	if not Flags.all(w).is_empty():
		return "an older world has no flags"
	if Strike.expected(w, Story.home_place(w)):
		print("  (a band was expected when it was saved)")
	var home := Story.home_place(w)
	if home == "":
		return "the player should have a home"
	if _go(w, {"type": "flag", "x": int(w.pc_entity().pos.x), "y": int(w.pc_entity().pos.y), "note": "Left raft here"}) != "":
		return "a flag on the player's world"
	var pc_home := Places.area(w, home)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, home, "greedy", {"n": 3}):
		return "a band should come"
	var on := _band(w, home)
	on["nature"] = BOLD.duplicate()
	if on.has("lead") and w.entities.get(int(on.lead)) != null:
		w.entities[int(on.lead)].ai["traits"] = BOLD.duplicate()
	var s := Story.state(w, home)
	for it in s.next.duplicate():
		if String(it.do) == "petition" and int(it.p.get("on", -1)) == int(on.id):
			s.next.erase(it)
			Story.answered(w, defs, it.p, "refuse")
	if not on.has("strike"):
		return "the strike planned (%s)" % [on]
	print("  (%s: a band of %d refused at %02d:00, by %s at %02d:00; %d at home)" % [home, int(on.n), Clock.hour(w.time), Strike.by(on), Clock.hour(int(on.strike)), Places.members(w, home).size()])
	var t0 := w.time
	_run(w, 6)
	print("  (after 6 h: stage %s, set out %d, watch kept %d)" % [on.get("stage", "gone"), _events(w, "raid_set_out", t0).size(), _events(w, "watch_kept", t0).size()])
	var w2 := _reload(w)
	if w2 == null or Flags.all(w2).size() != 1 or _json(w) != _json(w2):
		return "the player's world saves and loads with its flag"
	if pc_home.size == Vector2i.ZERO:
		return "the home has an area"
	var own := []
	for i in range(evs0, w.events.size()):
		if w.events[i].kind == "invariant_failed":
			for x in w.events[i].data.problems:
				if not known.has(x):
					own.append(x)
	return "" if own.is_empty() else "invariants: %s" % [own.slice(0, 4)]
