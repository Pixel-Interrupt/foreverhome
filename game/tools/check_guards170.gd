extends "res://tools/check_escort160.gd"
## 1.7 (guards_say_why; the designer: "1.7 should explain why, and let far-off warlike villages send guards for
## more pay"): a mercenary village past the near reach sends guards, who ask more the further they walk, by the
## same rate; and with nobody for hire the trading band's sheet has why. tests/test_guards170.py runs it.
##   godot --headless --path game --script res://tools/check_guards170.gd [-- --only name]

const Ways := preload("res://sim/systems/ways.gd")
const TripG := preload("res://sim/systems/trip.gd")

const GUARDS := ["far_off_they_ask_more", "a_far_village_guards_a_load", "nobody_for_hire_and_why", "near_ones_are_asked_first"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	if args.has("save"):   # (a world for ui_bands170_check: nobody for hire)
		var t := _gathering()
		_content(t.w)
		var f := FileAccess.open(String(args.save), FileAccess.WRITE)
		f.store_string(Codec.to_json(Codec.to_dict(t.w, defs, UTC)))
		f.close()
		quit(0)
		return
	var only := String(args.get("only", ""))
	var failed := 0
	for name in GUARDS:
		if only != "" and name != only:
			continue
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The walk from `pid` to everywhere else made `tiles` long, as if measured so.
func _stretch(w, pid: String, tiles: float) -> void:
	for p in w.map.places:
		var o := String(p.id)
		if o == pid or not w.place_ids.has(o):
			continue
		var e = w.entities[int(w.place_ids[pid if pid < o else o])]
		if not e.ai.has(Ways.KEY):
			e.ai[Ways.KEY] = {}
		e.ai[Ways.KEY][o if pid < o else pid] = [roundi(tiles * Ways.TYPICAL * 10.0), -1, Clock.day(w.time), "", 0, 0]


## Everybody fed, well thought of, and with other ends than fighting.
func _content(w) -> void:
	for p in w.map.places:
		var pid := String(p.id)
		if Places.members(w, pid).is_empty():
			continue
		for m in Places.members(w, pid):
			m.needs["esteem"] = 95.0
			if String(m.ai.get("aim", {}).get("skill", "")) == "melee":
				m.ai.erase("aim")
		var st = Places.fullest_store(w, defs, Places.area(w, pid))
		if st != null:
			_give(w, st.storage, "dried_meat", 40 * Places.members(w, pid).size())


func far_off_they_ask_more() -> String:
	var t := _gathering()
	if t.has("why"):
		return t.why
	var w = t.w
	var asks := {}
	for d in [200.0, 320.0, 457.0, 600.0]:
		_stretch(w, t.merc, d)
		var rows: Array = Escort.for_hire(w, defs).filter(func(o): return o.merc == t.merc)
		if rows.is_empty():
			return "nobody from %d tiles off: %s" % [int(d), Escort.villages(w, defs, Places.home_id(w, w.pc_entity()))]
		var one: Dictionary = rows.filter(func(o): return asks.is_empty() or o.m.id == int(asks.id))[0]
		asks["id"] = one.m.id
		asks[int(d)] = float(one.asks)
		asks["h%d" % int(d)] = float(one.come)
	print("   ", asks)
	if absf(asks[200] - asks[320]) > 0.01:
		return "near by, the walk was never charged for, and it is now: %s" % [asks]
	if asks[457] <= asks[320] * 1.05 or asks[600] <= asks[457] * 1.05:
		return "further off they ask no more: %s" % [asks]
	# the same rate: what is added is the hours of the walk past the reach, there and back
	var hours: float = 2.0 * Ways.hours(defs, Ways.between(w, Places.home_id(w, w.pc_entity()), t.to))
	var more: float = asks[320] * (hours + 2.0 * Ways.hours(defs, 457.0 - Escort.REACH)) / hours
	if absf(more - asks[457]) > 0.5:
		return "not at the same rate: %.1f, and %.1f by the hours" % [asks[457], more]
	_stretch(w, t.merc, 700.0)
	return "" if Escort.for_hire(w, defs).filter(func(o): return o.merc == t.merc).is_empty() else "more than a day's walk off, and for hire"


## A village's own load, the only mercenaries 450 tiles off: sent for, waited for, and there by the hours they walk.
func a_far_village_guards_a_load() -> String:
	var t := _there()
	var w = t.w
	_stretch(w, t.merc, 450.0)
	for p in w.map.places:   # nobody nearer cares to go
		if String(p.id) != t.merc:
			for m in Places.members(w, String(p.id)):
				m.needs["esteem"] = 95.0
				m.skills["melee"] = 0.0
				m.ai.erase("aim")
	for row in Trouble.fighters(w, defs, t.merc):
		row[1].needs["esteem"] = 5.0
	var n := _go(t, 90)
	if n < 1:
		return "nobody hired from 450 tiles off: %s" % [Escort.villages(w, defs, t.from)]
	var come: float = (int(t.c.ai.round.meet) - w.time) / float(Clock.HOUR)
	if absf(come - 8.5) > 0.6:
		return "the load waits %.1f hours for a walk of 7.5" % come
	return "" if Array(Invariants.check(w, defs)).is_empty() else str(Invariants.check(w, defs))


func near_ones_are_asked_first() -> String:
	var t := _there()
	_stretch(t.w, t.merc, 450.0)
	var got := Escort.villages(t.w, defs, t.from)
	return "" if got.size() > 1 and got[-1][1] == t.merc and got[0][1] != t.merc else "the far mercenaries not last: %s" % [got]


func nobody_for_hire_and_why() -> String:
	var t := _gathering()
	if t.has("why"):
		return t.why
	var w = t.w
	if Escort.Lazy.l("res://sim/systems/escort.gd").why_none(w, defs) != "":
		return "somebody is for hire, and it says %s" % Escort.Lazy.l("res://sim/systems/escort.gd").why_none(w, defs)
	_content(w)
	var said := {"content": Escort.Lazy.l("res://sim/systems/escort.gd").why_none(w, defs)}
	_stretch(w, t.merc, 700.0)
	said["and far"] = Escort.Lazy.l("res://sim/systems/escort.gd").why_none(w, defs)
	var home := Places.home_id(w, w.pc_entity())
	_stretch(w, home, 900.0)
	said["far"] = Escort.Lazy.l("res://sim/systems/escort.gd").why_none(w, defs)
	print("   ", said)
	if said.content != "nobody near needs the work":
		return "all of them fed and content: '%s'" % said.content
	if not String(said["and far"]).begins_with("nobody near ") or not String(said["and far"]).ends_with(" is too far"):
		return "the mercenaries 700 tiles off: '%s'" % said["and far"]
	if not String(said.far).ends_with("is too far") or String(said.far).contains("near"):
		return "everyone 900 tiles off: '%s'" % said.far
	return ""
