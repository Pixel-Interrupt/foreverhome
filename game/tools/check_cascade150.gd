extends "res://tools/check_market132.gd"
## 1.5 (cascading_trade; the designer: "If I walk up the road and sell the next village more iron tools they
## need, they should be trading their surplus to the next village for what they DO need, and so on. Does that
## happen today? If not let's build it."): Rounds.glut. tests/test_cascade150.py runs it;
## tools/census_cascade150.gd follows a pile of tools over a season on a made map.

const CASCADE := ["a_pile_is_a_reason_to_go", "nothing_over_and_they_stay", "it_goes_to_who_lacks_it", "and_on_to_the_next"]
const TOOL := "axe"
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in CASCADE:
		if only != "" and name != only:
			continue
		var msg = call(name)
		msg = msg if msg is String else "stopped by an error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _process(_d: float) -> bool:
	return true


## A summer's day: every village fed, with firewood, and nothing a caravan would take; nobody has a coin.
func _even() -> World:
	var w := _world()
	if a == "":
		return null
	_at(w, "summer", 2, 7)
	for m in Rounds.markets(w, defs):
		_stores(w, String(m.id), 15.0)
	return w


func _m(w: World, pid: String, ms: Array) -> Dictionary:
	return ms.filter(func(x): return String(x.id) == pid)[0]


func _heads(w: World, pid: String) -> int:
	return Places.members(w, pid).size()


func a_pile_is_a_reason_to_go() -> String:
	var w := _even()
	if w == null:
		return "setup: two villages in reach"
	var ms: Array = Rounds.markets(w, defs)
	if Rounds.trade_reason(_m(w, a, ms)) != "":
		return "setup: no other reason: %s" % Rounds.trade_reason(_m(w, a, ms))
	_put(w, a, TOOL, _heads(w, a) + 6)
	if not Rounds.glut(w, defs, _m(w, a, ms), ms):
		return "six axes over, and a neighbour with none: %s" % _m(w, b, ms).get("takes")
	print("   %s's axes would be worth %.0f more at %s" % [a, _m(w, b, ms).takes, b])
	return ""


func nothing_over_and_they_stay() -> String:
	var w := _even()
	_put(w, a, TOOL, _heads(w, a))
	var ms: Array = Rounds.markets(w, defs)
	if Rounds.glut(w, defs, _m(w, a, ms), ms):
		return "one a head is their own"
	_put(w, a, TOOL, 6)
	for m in ms:
		if String(m.id) != a:
			_put(w, String(m.id), TOOL, _heads(w, String(m.id)) + 6)
	return "" if not Rounds.glut(w, defs, _m(w, a, ms), ms) else "everyone has a pile: nobody to walk to"


func it_goes_to_who_lacks_it() -> String:
	var w := _even()
	_put(w, a, TOOL, _heads(w, a) + 8)
	for m in Rounds.markets(w, defs):
		if String(m.id) != a and String(m.id) != b:
			_put(w, String(m.id), TOOL, _heads(w, String(m.id)) + 8)
	var ms: Array = Rounds.markets(w, defs)
	var m := _m(w, a, ms)
	if not Rounds.glut(w, defs, m, ms):
		return "a reason to go"
	var to := Rounds.target(m, "goods", ms)
	return "" if to == b else "to the one without, %s: %s" % [b, to]


## A pile handed to one village, and nobody eats or works: only the traders walk, for a year and a half of days.
func and_on_to_the_next() -> String:
	var w := _even()
	var ms: Array = Rounds.markets(w, defs)
	if ms.size() < 3:
		return "setup: three villages"
	for m in ms:
		_put(w, String(m.id), "wool_cloth" if defs.has("items", "wool_cloth") else "hide", 24)   # (something of their own to pay with; 1.6, ordinary_day_trade: enough to make the walk worth it)
	_put(w, a, TOOL, _heads(w, a) + 40)
	var since := w.events.size()
	for d in 90:
		w.time += Clock.DAY
		Rounds._day(w, defs, true)
	var hands := []   # [who had them, who has them now], in order
	for ev in _events(w, "round_dealt", since):
		for side in ["sold", "paid", "bought", "got"]:
			var stuff = ev.data.get(side, {})
			if stuff is Dictionary and stuff.has(TOOL):
				hands.append([String(ev.data.from), String(ev.data.to)] if side in ["sold", "paid"] else [String(ev.data.to), String(ev.data.from)])
	print("   axes went %s" % [hands.map(func(h): return "%s to %s" % h)])
	var had := {}   # those the pile has reached
	var on := false
	for h in hands:
		if h[0] == a:
			had[h[1]] = true
		elif had.has(h[0]) and h[1] != a:
			on = true
	if not on:
		return "nobody passed them on"
	var bad := Invariants.check(w, defs)
	return "" if bad.is_empty() else "invariants: %s" % [bad]
